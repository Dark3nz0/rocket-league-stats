-- A soft-deleted match must not block reuse of its external id: uniqueness only among active matches.
ALTER TABLE matches DROP CONSTRAINT IF EXISTS matches_external_match_id_key;
CREATE UNIQUE INDEX matches_external_match_id_active_uq ON matches (external_match_id) WHERE deleted_at IS NULL;
