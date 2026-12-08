-- V7 (DB-1, ADR 0003): remove database logic.
--  * team_name_on() / team_label() SQL functions become a view (v_team_roster_label) plus an inline subquery
--  * the check_human_one_side trigger goes: the rule lives in ingestion (a human on both sides is a 400) and the loaders
-- The audit triggers and the date-overlap exclusion constraints stay for now (see ADR 0003).

-- fallback label of a team nobody named: the humans of its latest match, joined with ' / '
CREATE VIEW v_team_roster_label AS
SELECT r.team_id, string_agg(p.name, ' / ' ORDER BY p.name) AS label
FROM v_team_match_roster r
JOIN players p ON p.id = r.player_id
JOIN (SELECT team_id, MAX(match_id) AS match_id FROM v_team_match_roster GROUP BY team_id) lm
  ON lm.team_id = r.team_id AND lm.match_id = r.match_id
GROUP BY r.team_id;

-- v_match_results: same columns, no function call
CREATE OR REPLACE VIEW v_match_results AS
SELECT m.id, m.legacy_sqlite_id, m.played_on, m.played_at, m.game_mode_id,
       m.blue_team_id, m.orange_team_id,
       CAST(COALESCE((SELECT n.name FROM team_names n WHERE n.team_id = m.blue_team_id
                 ORDER BY CASE WHEN COALESCE(n.valid_from, DATE '0001-01-01') <= m.played_on
                                AND COALESCE(n.valid_to, DATE '9999-12-31') > m.played_on THEN 0 ELSE 1 END,
                          CASE WHEN n.valid_from IS NULL THEN 0 ELSE 1 END, n.valid_from DESC
                 LIMIT 1),
                (SELECT l.label FROM v_team_roster_label l WHERE l.team_id = m.blue_team_id)) AS VARCHAR) AS blue_team_name,
       CAST(COALESCE((SELECT n.name FROM team_names n WHERE n.team_id = m.orange_team_id
                 ORDER BY CASE WHEN COALESCE(n.valid_from, DATE '0001-01-01') <= m.played_on
                                AND COALESCE(n.valid_to, DATE '9999-12-31') > m.played_on THEN 0 ELSE 1 END,
                          CASE WHEN n.valid_from IS NULL THEN 0 ELSE 1 END, n.valid_from DESC
                 LIMIT 1),
                (SELECT l.label FROM v_team_roster_label l WHERE l.team_id = m.orange_team_id)) AS VARCHAR) AS orange_team_name,
       m.blue_score, m.orange_score, m.blue_led, m.orange_led, m.went_overtime,
       m.is_final, m.notes, m.image_asset_id, m.ingestion_source, m.external_match_id, m.created_at,
       date_trunc('week',    m.played_on)::date AS week_start,
       date_trunc('quarter', m.played_on)::date AS quarter_start,
       date_trunc('year',    m.played_on)::date AS year_start,
       CASE WHEN m.blue_score > m.orange_score THEN 'BLUE'
            WHEN m.orange_score > m.blue_score THEN 'ORANGE'
            ELSE 'DRAW' END AS winning_side,
       -- side that finished with 0 goals while the other scored (donut)
       CASE WHEN m.blue_score = 0 AND m.orange_score > 0 THEN 'BLUE'
            WHEN m.orange_score = 0 AND m.blue_score > 0 THEN 'ORANGE' END AS rosca_side,
       -- side that led and still lost
       CASE WHEN m.blue_score > m.orange_score AND m.orange_led THEN 'ORANGE'
            WHEN m.orange_score > m.blue_score AND m.blue_led   THEN 'BLUE' END AS mazapan_side
FROM matches m;

-- v_team_totals: same columns, no function call
CREATE OR REPLACE VIEW v_team_totals AS
SELECT t.id AS team_id, CAST(COALESCE((SELECT n.name FROM team_names n WHERE n.team_id = t.id
                 ORDER BY CASE WHEN COALESCE(n.valid_from, DATE '0001-01-01') <= CURRENT_DATE
                                AND COALESCE(n.valid_to, DATE '9999-12-31') > CURRENT_DATE THEN 0 ELSE 1 END,
                          CASE WHEN n.valid_from IS NULL THEN 0 ELSE 1 END, n.valid_from DESC
                 LIMIT 1),
                (SELECT l.label FROM v_team_roster_label l WHERE l.team_id = t.id)) AS VARCHAR) AS name,
       (SELECT COUNT(*) > 0 FROM team_names n WHERE n.team_id = t.id) AS has_name,
       COUNT(*)                                  AS matches_played,
       COUNT(*) FILTER (WHERE v.result = 'WIN')  AS wins,
       COUNT(*) FILTER (WHERE v.result = 'LOSS') AS losses,
       COUNT(*) FILTER (WHERE v.result = 'DRAW') AS draws,
       SUM(v.goals_for) AS goals_for, SUM(v.goals_against) AS goals_against,
       SUM(v.points) AS points, SUM(v.assists) AS assists, SUM(v.saves) AS saves, SUM(v.shots) AS shots,
       SUM(v.own_goals) AS own_goals,
       COUNT(*) FILTER (WHERE v.rosca)        AS roscas,
       COUNT(*) FILTER (WHERE v.super_rosca)  AS super_roscas,
       COUNT(*) FILTER (WHERE v.mazapan)      AS mazapans,
       COUNT(*) FILTER (WHERE v.comeback_win) AS comeback_wins,
       (SELECT COUNT(*) FROM championships c WHERE c.team_id = t.id) AS championships
FROM teams t
JOIN v_team_match_results v ON v.team_id = t.id
GROUP BY t.id;

-- v_team_current: same columns, no function call
CREATE OR REPLACE VIEW v_team_current AS
SELECT t.id AS team_id,
       CAST(COALESCE((SELECT n.name FROM team_names n WHERE n.team_id = t.id
                 ORDER BY CASE WHEN COALESCE(n.valid_from, DATE '0001-01-01') <= CURRENT_DATE
                                AND COALESCE(n.valid_to, DATE '9999-12-31') > CURRENT_DATE THEN 0 ELSE 1 END,
                          CASE WHEN n.valid_from IS NULL THEN 0 ELSE 1 END, n.valid_from DESC
                 LIMIT 1),
                (SELECT l.label FROM v_team_roster_label l WHERE l.team_id = t.id)) AS VARCHAR) AS name,
       EXISTS (SELECT 1 FROM team_names n WHERE n.team_id = t.id) AS has_name,
       (SELECT l.asset_id FROM team_logos l WHERE l.team_id = t.id AND l.kind_code = 'LOGO'
         AND COALESCE(l.valid_to, DATE 'infinity') > CURRENT_DATE
         ORDER BY l.valid_from DESC NULLS LAST LIMIT 1) AS logo_asset_id,
       (SELECT l.asset_id FROM team_logos l WHERE l.team_id = t.id AND l.kind_code = 'SCENE'
         AND COALESCE(l.valid_to, DATE 'infinity') > CURRENT_DATE
         ORDER BY l.valid_from DESC NULLS LAST LIMIT 1) AS scene_asset_id
FROM teams t;

-- v_team_logo_gaps: same columns, no function call
CREATE OR REPLACE VIEW v_team_logo_gaps AS
SELECT t.id AS team_id, CAST(COALESCE((SELECT n.name FROM team_names n WHERE n.team_id = t.id
                 ORDER BY CASE WHEN COALESCE(n.valid_from, DATE '0001-01-01') <= CURRENT_DATE
                                AND COALESCE(n.valid_to, DATE '9999-12-31') > CURRENT_DATE THEN 0 ELSE 1 END,
                          CASE WHEN n.valid_from IS NULL THEN 0 ELSE 1 END, n.valid_from DESC
                 LIMIT 1),
                (SELECT l.label FROM v_team_roster_label l WHERE l.team_id = t.id)) AS VARCHAR) AS name, k.code AS missing_kind
FROM teams t CROSS JOIN logo_kinds k
WHERE k.code IN ('LOGO', 'SCENE') AND NOT EXISTS (SELECT 1 FROM team_logos l WHERE l.team_id = t.id AND l.kind_code = k.code
                  AND COALESCE(l.valid_to, DATE 'infinity') > CURRENT_DATE);

-- v_team_final_stats: same columns, no function call
CREATE OR REPLACE VIEW v_team_final_stats AS
SELECT v.team_id, CAST(COALESCE((SELECT n.name FROM team_names n WHERE n.team_id = v.team_id
                 ORDER BY CASE WHEN COALESCE(n.valid_from, DATE '0001-01-01') <= CURRENT_DATE
                                AND COALESCE(n.valid_to, DATE '9999-12-31') > CURRENT_DATE THEN 0 ELSE 1 END,
                          CASE WHEN n.valid_from IS NULL THEN 0 ELSE 1 END, n.valid_from DESC
                 LIMIT 1),
                (SELECT l.label FROM v_team_roster_label l WHERE l.team_id = v.team_id)) AS VARCHAR) AS name,
       COUNT(*)                                  AS finals_played,
       COUNT(*) FILTER (WHERE v.result = 'WIN')  AS finals_won,
       COUNT(*) FILTER (WHERE v.result = 'LOSS') AS finals_lost,
       SUM(v.goals_for) AS goals_for, SUM(v.goals_against) AS goals_against,
       SUM(v.points) AS points, SUM(v.assists) AS assists, SUM(v.saves) AS saves, SUM(v.shots) AS shots,
       SUM(v.own_goals) AS own_goals,
       COUNT(*) FILTER (WHERE v.rosca)        AS roscas,
       COUNT(*) FILTER (WHERE v.super_rosca)  AS super_roscas,
       COUNT(*) FILTER (WHERE v.mazapan)      AS mazapans,       -- led the final and lost it
       COUNT(*) FILTER (WHERE v.comeback_win) AS comeback_wins,
       MIN(v.played_on) AS first_final_on, MAX(v.played_on) AS last_final_on
FROM v_team_match_results v
WHERE v.is_final
GROUP BY v.team_id;

-- v_champions_incomplete: same columns, no function call
CREATE OR REPLACE VIEW v_champions_incomplete AS
SELECT c.id AS championship_id, c.won_on, c.team_id, CAST(COALESCE((SELECT n.name FROM team_names n WHERE n.team_id = c.team_id
                 ORDER BY CASE WHEN COALESCE(n.valid_from, DATE '0001-01-01') <= c.won_on
                                AND COALESCE(n.valid_to, DATE '9999-12-31') > c.won_on THEN 0 ELSE 1 END,
                          CASE WHEN n.valid_from IS NULL THEN 0 ELSE 1 END, n.valid_from DESC
                 LIMIT 1),
                (SELECT l.label FROM v_team_roster_label l WHERE l.team_id = c.team_id)) AS VARCHAR) AS label,
       NOT EXISTS (SELECT 1 FROM team_names n WHERE n.team_id = c.team_id) AS needs_name,
       NOT EXISTS (SELECT 1 FROM team_logos l WHERE l.team_id = c.team_id AND l.kind_code = 'LOGO') AS needs_logo,
       NOT EXISTS (SELECT 1 FROM team_logos l WHERE l.team_id = c.team_id AND l.kind_code = 'SCENE') AS needs_scene
FROM championships c
WHERE NOT EXISTS (SELECT 1 FROM team_names n WHERE n.team_id = c.team_id)
   OR NOT EXISTS (SELECT 1 FROM team_logos l WHERE l.team_id = c.team_id AND l.kind_code = 'LOGO')
   OR NOT EXISTS (SELECT 1 FROM team_logos l WHERE l.team_id = c.team_id AND l.kind_code = 'SCENE');

DROP TRIGGER trg_human_one_side ON match_player_stats;
DROP FUNCTION check_human_one_side();
DROP FUNCTION team_label(BIGINT, DATE);
DROP FUNCTION team_name_on(BIGINT, DATE);
