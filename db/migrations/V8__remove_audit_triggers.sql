-- ADR 0003: the audit log is written by the application (audit package), not by triggers.
-- audit_log table and its rows stay; only the trigger machinery goes.
DROP TRIGGER trg_audit_players ON players;
DROP TRIGGER trg_audit_teams ON teams;
DROP TRIGGER trg_audit_team_names ON team_names;
DROP TRIGGER trg_audit_team_logos ON team_logos;
DROP TRIGGER trg_audit_assets ON assets;
DROP TRIGGER trg_audit_matches ON matches;
DROP TRIGGER trg_audit_match_player_stats ON match_player_stats;
DROP TRIGGER trg_audit_championships ON championships;
DROP TRIGGER trg_audit_champ_roster ON championship_roster;
DROP TRIGGER trg_audit_tournament_placements ON tournament_placements;
DROP TRIGGER trg_audit_player_logos ON player_logos;
DROP TRIGGER trg_audit_record_entries ON record_entries;
DROP TRIGGER trg_audit_skill_ratings ON player_skill_ratings;
DROP TRIGGER trg_audit_team_members ON team_members;
DROP TRIGGER trg_audit_tournament_links ON tournament_format_links;
DROP TRIGGER trg_audit_tournaments ON tournaments;
DROP FUNCTION audit_row();
