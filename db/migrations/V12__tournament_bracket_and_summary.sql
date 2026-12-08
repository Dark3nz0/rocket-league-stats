-- Side tournaments: Challonge bracket type and a free-text summary of what happened.
-- The logo (logo_asset_id) is one per tournament and does not change over time, so it stays a plain column.
CREATE TABLE tournament_bracket_types (
    code VARCHAR(30) PRIMARY KEY,
    name VARCHAR(60) NOT NULL
);
INSERT INTO tournament_bracket_types (code, name) VALUES
    ('SINGLE_ELIMINATION', 'Single elimination'),
    ('DOUBLE_ELIMINATION', 'Double elimination'),
    ('ROUND_ROBIN', 'Round robin'),
    ('SWISS', 'Swiss'),
    ('FREE_FOR_ALL', 'Free for all'),
    ('OTHER', 'Other');

ALTER TABLE tournaments
    ADD COLUMN bracket_type VARCHAR(30) REFERENCES tournament_bracket_types(code),
    ADD COLUMN summary      TEXT;   -- what happened there (Challonge result, notable moments)
