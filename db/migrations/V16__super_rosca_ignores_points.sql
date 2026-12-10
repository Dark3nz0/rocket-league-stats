-- V16: super rosca ignores points (decision of the owner, Q27).
-- A side has a super rosca when every player on it (bots included) is at 0 in goals, assists, saves and shots.
-- Points are no longer part of the test. Same columns as before, so the views that read these two keep working.
-- Past matches are re-derived automatically: nothing is stored.

CREATE OR REPLACE VIEW v_player_match_results AS
WITH side_totals AS (
    SELECT match_id, side, SUM(goals + assists + saves + shots) AS total
    FROM match_player_stats GROUP BY match_id, side
)
SELECT mps.player_id, pl.is_bot, mps.match_id, r.played_on, r.week_start, r.quarter_start, r.year_start,
       r.is_final, mps.side,
       mps.points, mps.goals, mps.assists, mps.saves, mps.shots, mps.own_goals, mps.mvp,
       CASE mps.side WHEN 'BLUE' THEN r.blue_score ELSE r.orange_score END AS team_goals,
       CASE mps.side WHEN 'BLUE' THEN r.orange_score ELSE r.blue_score END AS opponent_goals,
       CASE WHEN r.winning_side = 'DRAW' THEN 'DRAW'
            WHEN r.winning_side = mps.side THEN 'WIN'
            ELSE 'LOSS' END AS result,
       COALESCE(r.rosca_side = mps.side, FALSE)             AS rosca,          -- the whole team scored 0; every member gets it
       COALESCE(st.total = 0, FALSE)                        AS super_rosca,
       COALESCE(r.mazapan_side = mps.side, FALSE)           AS mazapan,        -- blew a lead
       COALESCE(r.mazapan_side IS NOT NULL AND r.mazapan_side <> mps.side, FALSE) AS comeback_win
FROM match_player_stats mps
JOIN players pl        ON pl.id = mps.player_id
JOIN v_match_results r ON r.id = mps.match_id
JOIN side_totals st    ON st.match_id = mps.match_id AND st.side = mps.side;
CREATE OR REPLACE VIEW v_team_match_results AS
WITH side_stats AS (
    SELECT mps.match_id, mps.side,
           SUM(mps.points) AS points, SUM(mps.goals) AS goals, SUM(mps.assists) AS assists,
           SUM(mps.saves) AS saves, SUM(mps.shots) AS shots, SUM(mps.own_goals) AS own_goals
    FROM match_player_stats mps JOIN players pl ON pl.id = mps.player_id AND NOT pl.is_bot
    GROUP BY mps.match_id, mps.side
),
screen_totals AS (
    SELECT match_id, side, SUM(goals + assists + saves + shots) AS total
    FROM match_player_stats GROUP BY match_id, side
),
sides AS (
    SELECT id AS match_id, 'BLUE' AS side, blue_team_id AS team_id, blue_score AS goals_for, orange_score AS goals_against,
           played_on, week_start, quarter_start, year_start, is_final, winning_side, rosca_side, mazapan_side
    FROM v_match_results WHERE blue_team_id IS NOT NULL
    UNION ALL
    SELECT id, 'ORANGE', orange_team_id, orange_score, blue_score,
           played_on, week_start, quarter_start, year_start, is_final, winning_side, rosca_side, mazapan_side
    FROM v_match_results WHERE orange_team_id IS NOT NULL
)
SELECT s.team_id, s.match_id, s.side, s.played_on, s.week_start, s.quarter_start, s.year_start, s.is_final,
       s.goals_for, s.goals_against,
       CASE WHEN s.winning_side = 'DRAW' THEN 'DRAW' WHEN s.winning_side = s.side THEN 'WIN' ELSE 'LOSS' END AS result,
       COALESCE(s.rosca_side = s.side, FALSE)                                   AS rosca,
       COALESCE(sc.total = 0, FALSE)                                            AS super_rosca,
       COALESCE(s.mazapan_side = s.side, FALSE)                                 AS mazapan,
       COALESCE(s.mazapan_side IS NOT NULL AND s.mazapan_side <> s.side, FALSE) AS comeback_win,
       COALESCE(ss.points, 0) AS points, COALESCE(ss.assists, 0) AS assists, COALESCE(ss.saves, 0) AS saves,
       COALESCE(ss.shots, 0) AS shots, COALESCE(ss.own_goals, 0) AS own_goals
FROM sides s
LEFT JOIN side_stats ss    ON ss.match_id = s.match_id AND ss.side = s.side
LEFT JOIN screen_totals sc ON sc.match_id = s.match_id AND sc.side = s.side;
