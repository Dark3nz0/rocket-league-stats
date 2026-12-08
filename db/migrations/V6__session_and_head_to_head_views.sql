-- V6: views that replace the old SQL Server stored procedures (nightly summaries, head to head, current streaks).
-- Plain SELECTs only (CASE, GROUP BY, joins, window functions): no functions or procedures in the database.

-- one row per night
CREATE VIEW v_session_summary AS
SELECT r.played_on,
       COUNT(*)                                                    AS matches,
       SUM(CASE WHEN r.rosca_side IS NOT NULL THEN 1 ELSE 0 END)   AS roscas,
       SUM(CASE WHEN r.is_final THEN 1 ELSE 0 END)                 AS finals,
       (SELECT COUNT(DISTINCT t.team_id) FROM v_team_match_results t WHERE t.played_on = r.played_on) AS teams,
       (SELECT COUNT(DISTINCT p.player_id) FROM v_player_match_results p WHERE p.played_on = r.played_on AND NOT p.is_bot) AS players
FROM v_match_results r
GROUP BY r.played_on;

-- one row per player per night (bots included, filter with is_bot)
CREATE VIEW v_session_player_summary AS
SELECT v.played_on, v.player_id, v.is_bot,
       COUNT(*)                                          AS matches,
       SUM(CASE WHEN v.result = 'WIN'  THEN 1 ELSE 0 END) AS wins,
       SUM(CASE WHEN v.result = 'LOSS' THEN 1 ELSE 0 END) AS losses,
       SUM(CASE WHEN v.result = 'DRAW' THEN 1 ELSE 0 END) AS draws,
       SUM(v.points) AS points, SUM(v.goals) AS goals, SUM(v.assists) AS assists, SUM(v.saves) AS saves,
       SUM(v.shots) AS shots, SUM(v.own_goals) AS own_goals,
       SUM(CASE WHEN v.mvp   THEN 1 ELSE 0 END) AS mvps,
       SUM(CASE WHEN v.rosca THEN 1 ELSE 0 END) AS roscas
FROM v_player_match_results v
GROUP BY v.played_on, v.player_id, v.is_bot;

-- one row per team per night
CREATE VIEW v_session_team_summary AS
SELECT v.played_on, v.team_id,
       COUNT(*)                                          AS matches,
       SUM(CASE WHEN v.result = 'WIN'  THEN 1 ELSE 0 END) AS wins,
       SUM(CASE WHEN v.result = 'LOSS' THEN 1 ELSE 0 END) AS losses,
       SUM(CASE WHEN v.result = 'DRAW' THEN 1 ELSE 0 END) AS draws,
       SUM(v.goals_for) AS goals_for, SUM(v.goals_against) AS goals_against,
       SUM(CASE WHEN v.rosca THEN 1 ELSE 0 END) AS roscas
FROM v_team_match_results v
GROUP BY v.played_on, v.team_id;

-- every match seen from each team against its opponent (filter by team_id and opponent_id)
CREATE VIEW v_team_head_to_head AS
SELECT a.team_id, b.team_id AS opponent_id, a.match_id, a.played_on,
       a.goals_for, a.goals_against, a.result, a.rosca, b.rosca AS opponent_rosca
FROM v_team_match_results a
JOIN v_team_match_results b ON b.match_id = a.match_id AND b.side <> a.side;

-- every match seen from each player against each player on the other side
CREATE VIEW v_player_head_to_head AS
SELECT a.player_id, b.player_id AS opponent_id, a.is_bot, b.is_bot AS opponent_is_bot, a.match_id, a.played_on,
       a.team_goals, a.opponent_goals, a.result, a.rosca, b.rosca AS opponent_rosca
FROM v_player_match_results a
JOIN v_player_match_results b ON b.match_id = a.match_id AND b.side <> a.side;

-- teammates that won together in the same match (who won most with whom on a night)
CREATE VIEW v_player_shared_wins AS
SELECT a.played_on, a.player_id, b.player_id AS teammate_id, COUNT(*) AS shared_wins
FROM v_player_match_results a
JOIN v_player_match_results b ON b.match_id = a.match_id AND b.side = a.side AND b.player_id <> a.player_id
WHERE a.result = 'WIN'
GROUP BY a.played_on, a.player_id, b.player_id;

-- current championship streaks: the run of weekly championship results that ends at the player's latest week
CREATE VIEW v_player_championship_current AS
WITH numbered AS (
    SELECT player_id, week_start, result,
           ROW_NUMBER() OVER (PARTITION BY player_id ORDER BY week_start)
         - ROW_NUMBER() OVER (PARTITION BY player_id, result ORDER BY week_start) AS grp
    FROM v_player_championship_weekly
),
runs AS (
    SELECT player_id, result, COUNT(*) AS len, MAX(week_start) AS last_week FROM numbered GROUP BY player_id, result, grp
),
latest AS (
    SELECT player_id, MAX(week_start) AS last_week FROM v_player_championship_weekly GROUP BY player_id
)
SELECT l.player_id,
       COALESCE(SUM(CASE WHEN r.result = 'WIN'  AND r.last_week = l.last_week THEN r.len END), 0) AS current_win_streak,
       COALESCE(SUM(CASE WHEN r.result = 'LOSS' AND r.last_week = l.last_week THEN r.len END), 0) AS current_loss_streak,
       l.last_week AS last_championship_week
FROM latest l JOIN runs r ON r.player_id = l.player_id
GROUP BY l.player_id, l.last_week;
