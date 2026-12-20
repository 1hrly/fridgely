-- Public reference storage times, imported from USDA FSIS FoodKeeper (CC0). Not user data.
-- All durations are hours. FoodKeeper assumes a home fridge at or below 4 °C (40 °F).
CREATE TABLE shelf_life (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  subtitle TEXT,
  category TEXT,
  keywords TEXT NOT NULL,
  pantry_min REAL, pantry_max REAL,
  pantry_opened_min REAL, pantry_opened_max REAL,
  fridge_min REAL, fridge_max REAL,
  fridge_opened_min REAL, fridge_opened_max REAL,
  freezer_min REAL, freezer_max REAL,
  tips TEXT,
  source TEXT NOT NULL,
  imported_at INTEGER NOT NULL DEFAULT (unixepoch())
);
