-- Other names a player is known by (typos, nicknames, merged duplicates). A typed name that matches an alias
-- resolves to the player instead of creating a new one.
CREATE TABLE player_aliases (
    id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    player_id  BIGINT       NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    alias      VARCHAR(100) NOT NULL CHECK (btrim(alias) <> ''),
    created_at TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);
CREATE UNIQUE INDEX uq_player_alias_ci ON player_aliases (lower(alias));
CREATE INDEX idx_player_aliases_player ON player_aliases (player_id);

-- known: Vic and Victor are Vict0r03
INSERT INTO player_aliases (player_id, alias)
SELECT p.id, a.alias FROM players p CROSS JOIN (VALUES ('Vic'), ('Victor')) AS a(alias)
WHERE p.name = 'Vict0r03' AND NOT EXISTS (SELECT 1 FROM players x WHERE lower(x.name) = lower(a.alias));
