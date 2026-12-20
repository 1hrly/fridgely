-- One shared counter, no device identifiers, addresses or photo data.
CREATE TABLE guest_usage (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  day TEXT NOT NULL,
  requests INTEGER NOT NULL
);
