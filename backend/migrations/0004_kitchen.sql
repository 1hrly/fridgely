-- Keep fridge_items as the only live stock table. Older rows retain their
-- original units and dates; ledger-managed rows use canonical quantities.
CREATE TABLE ingredient_catalog (
  id TEXT PRIMARY KEY,
  spec TEXT NOT NULL CHECK (json_valid(spec) AND json_extract(spec, '$.unit') IN ('g','ml','pcs'))
);

ALTER TABLE fridge_items ADD COLUMN catalog_id TEXT;
ALTER TABLE fridge_items ADD COLUMN initial_qty_base REAL CHECK (initial_qty_base > 0);
ALTER TABLE fridge_items ADD COLUMN zone TEXT NOT NULL DEFAULT 'fridge' CHECK (zone IN ('fridge','freezer','pantry'));
ALTER TABLE fridge_items ADD COLUMN zone_entered_at REAL;
ALTER TABLE fridge_items ADD COLUMN opened_at REAL;
ALTER TABLE fridge_items ADD COLUMN ripeness REAL NOT NULL DEFAULT 0 CHECK (ripeness BETWEEN 0 AND 1);
ALTER TABLE fridge_items ADD COLUMN last_event_id TEXT;

CREATE TABLE stock_ledger_events (
  sequence INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  event_id TEXT NOT NULL,
  batch_id TEXT NOT NULL,
  group_id TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('SCAN_IN','MANUAL_SCRUB','RECIPE_COOKED','PLATE_LOGGED',
    'MOVED_ZONE','NOTIFICATION_CALIBRATED','MARKED_SPOILED','OPENED','UNDO')),
  delta_qty_base REAL NOT NULL,
  timestamp REAL NOT NULL,
  payload TEXT NOT NULL CHECK (json_valid(payload)),
  base_unit TEXT NOT NULL CHECK (base_unit IN ('g','ml','pcs')),
  UNIQUE(user_id, event_id)
);
CREATE INDEX ledger_cursor ON stock_ledger_events(user_id, sequence);
CREATE INDEX ledger_batch ON stock_ledger_events(user_id, batch_id, sequence);
CREATE INDEX ledger_undo ON stock_ledger_events(user_id, group_id) WHERE kind = 'UNDO';

CREATE TABLE recipe_specs (
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  ingredients TEXT NOT NULL CHECK (json_type(ingredients) = 'array' AND json_array_length(ingredients) > 0),
  PRIMARY KEY(user_id, id)
);

CREATE TABLE user_targets (
  user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  servings INTEGER NOT NULL DEFAULT 1 CHECK (servings > 0),
  daily_kcal REAL CHECK (daily_kcal > 0),
  daily_protein REAL CHECK (daily_protein > 0),
  staples TEXT NOT NULL DEFAULT '{}' CHECK (json_type(staples) = 'object')
  -- users.checkin_hour remains the single preferred hour.
);

-- Identical retries are ignored by the INSERT. A reused ID with different
-- content must instead abort the entire transaction.
CREATE TRIGGER ledger_immutable BEFORE UPDATE ON stock_ledger_events
BEGIN
  SELECT RAISE(ABORT, 'ledger_conflict');
END;

CREATE TRIGGER ledger_apply AFTER INSERT ON stock_ledger_events
BEGIN
  SELECT CASE WHEN EXISTS (
    SELECT 1 FROM fridge_items WHERE id = NEW.batch_id AND user_id <> NEW.user_id
  ) OR (SELECT last_event_id FROM fridge_items WHERE id = NEW.batch_id)
        IS NOT json_extract(NEW.payload, '$.previousId')
    OR (NEW.kind = 'UNDO' AND NOT EXISTS (
      SELECT 1 FROM stock_ledger_events WHERE user_id = NEW.user_id AND group_id = NEW.group_id
        AND event_id = json_extract(NEW.payload, '$.previousId') AND kind <> 'UNDO'
    ))
    OR abs(json_extract(NEW.payload, '$.batch.remainingQtyBase') - NEW.delta_qty_base - COALESCE((
      SELECT quantity FROM fridge_items WHERE id = NEW.batch_id
        AND catalog_id = json_extract(NEW.payload, '$.batch.catalogId')
    ), 0)) > 0.000001
    THEN RAISE(ABORT, 'ledger_conflict') END;

  INSERT INTO fridge_items (id, user_id, name, category, quantity, unit, expires_at, status, created_at,
    updated_at, catalog_id, initial_qty_base, zone, zone_entered_at, opened_at, ripeness, last_event_id)
  VALUES (
    NEW.batch_id, NEW.user_id, json_extract(NEW.payload, '$.batch.name'), json_extract(NEW.payload, '$.batch.category'),
    json_extract(NEW.payload, '$.batch.remainingQtyBase'), NEW.base_unit, json_extract(NEW.payload, '$.batch.labelExpiryDate'),
    CASE WHEN json_extract(NEW.payload, '$.batch.remainingQtyBase') > 0 THEN 'active'
      WHEN NEW.kind = 'MARKED_SPOILED' THEN 'tossed' ELSE 'used' END,
    json_extract(NEW.payload, '$.batch.addedAt'), NEW.timestamp, json_extract(NEW.payload, '$.batch.catalogId'),
    json_extract(NEW.payload, '$.batch.initialQtyBase'), json_extract(NEW.payload, '$.batch.zone'),
    json_extract(NEW.payload, '$.batch.zoneEnteredAt'), json_extract(NEW.payload, '$.batch.openedAt'),
    json_extract(NEW.payload, '$.batch.visualRipenessScore'), NEW.event_id
  ) ON CONFLICT(id) DO UPDATE SET name=excluded.name, category=excluded.category, quantity=excluded.quantity,
    unit=excluded.unit, expires_at=excluded.expires_at, status=excluded.status, created_at=excluded.created_at,
    updated_at=excluded.updated_at, catalog_id=excluded.catalog_id, initial_qty_base=excluded.initial_qty_base,
    zone=excluded.zone, zone_entered_at=excluded.zone_entered_at, opened_at=excluded.opened_at,
    ripeness=excluded.ripeness, last_event_id=excluded.last_event_id;
END;

-- Predict from raw fields at read time. Never overwrite a printed date.
CREATE VIEW inventory_batches AS
SELECT i.id, i.user_id, i.name, i.category, i.quantity, i.unit, i.status, i.created_at, i.updated_at,
  i.catalog_id, i.quantity AS remaining_qty_base, i.initial_qty_base, i.zone, i.zone_entered_at,
  i.opened_at, i.ripeness, i.expires_at AS label_expiry_date, i.last_event_id,
  COALESCE(i.expires_at, i.zone_entered_at + 3600 * json_extract(c.spec, '$.' || i.zone || 'Hours')
    * (1 - 0.5 * i.ripeness) * CASE WHEN i.opened_at IS NULL THEN 1 ELSE json_extract(c.spec, '$.openedMultiplier') END
  ) AS expires_at
FROM fridge_items i LEFT JOIN ingredient_catalog c ON c.id = i.catalog_id;
