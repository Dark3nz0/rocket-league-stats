-- V5: mark dates nobody tracked. Loaders fill a reproducible random past date where the real one is unknown and set
-- dates_estimated, so the placeholders can be found and replaced by the real dates later.
ALTER TABLE team_names   ADD COLUMN dates_estimated BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE team_logos   ADD COLUMN dates_estimated BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE player_logos ADD COLUMN dates_estimated BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE tournaments  ADD COLUMN held_on_estimated BOOLEAN NOT NULL DEFAULT FALSE;

-- everything dated so far came from loaders (rename dates, logo changes), none from a person
UPDATE team_names   SET dates_estimated = TRUE WHERE valid_from IS NOT NULL OR valid_to IS NOT NULL;
UPDATE team_logos   SET dates_estimated = TRUE WHERE valid_from IS NOT NULL OR valid_to IS NOT NULL;
UPDATE player_logos SET dates_estimated = TRUE WHERE valid_from = DATE '2025-01-01' OR valid_to = DATE '2025-01-01';
