-- CAPTURER: may add matches (drafts, screenshots, new match) but not edit or delete saved data. Dormant until auth is on.
INSERT INTO roles (code) VALUES ('CAPTURER') ON CONFLICT DO NOTHING;
