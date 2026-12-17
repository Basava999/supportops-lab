-- Schema for the lab API. Runs once when the postgres volume is first created.
CREATE TABLE IF NOT EXISTS items (
    id         SERIAL PRIMARY KEY,
    name       VARCHAR(100) NOT NULL,
    note       VARCHAR(500) NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
INSERT INTO items (name, note) VALUES ('first-item', 'seeded by init.sql');
