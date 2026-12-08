-- V4: a bot may appear on both sides of one match (two bots both named "Bot", or the same bot name on each team).
-- The key of a stat row becomes (match, player, side). A human still plays for one side only.
ALTER TABLE match_player_stats DROP CONSTRAINT match_player_stats_pkey;
ALTER TABLE match_player_stats ADD PRIMARY KEY (match_id, player_id, side);

CREATE FUNCTION check_human_one_side() RETURNS trigger AS $$
BEGIN
    IF NOT (SELECT is_bot FROM players WHERE id = NEW.player_id)
       AND EXISTS (SELECT 1 FROM match_player_stats s
                   WHERE s.match_id = NEW.match_id AND s.player_id = NEW.player_id AND s.side <> NEW.side) THEN
        RAISE EXCEPTION 'player % plays for both sides of match %', NEW.player_id, NEW.match_id
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END
$$ LANGUAGE plpgsql;
CREATE TRIGGER trg_human_one_side BEFORE INSERT OR UPDATE ON match_player_stats
    FOR EACH ROW EXECUTE FUNCTION check_human_one_side();

DROP TRIGGER trg_audit_match_player_stats ON match_player_stats;
CREATE TRIGGER trg_audit_match_player_stats AFTER INSERT OR UPDATE OR DELETE ON match_player_stats
    FOR EACH ROW EXECUTE FUNCTION audit_row('match_id', 'player_id', 'side');
