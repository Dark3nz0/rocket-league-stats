-- Soft delete for matches: a deleted match keeps its row (and its stats) but disappears from every view.
-- Only the three views that read the matches table directly change; all others build on them.

ALTER TABLE matches ADD COLUMN deleted_at TIMESTAMPTZ;
CREATE INDEX idx_matches_deleted ON matches (deleted_at) WHERE deleted_at IS NOT NULL;

CREATE OR REPLACE VIEW v_match_results AS
SELECT id,
    legacy_sqlite_id,
    played_on,
    played_at,
    game_mode_id,
    blue_team_id,
    orange_team_id,
    COALESCE(( SELECT n.name
           FROM team_names n
          WHERE (n.team_id = m.blue_team_id)
          ORDER BY
                CASE
                    WHEN ((COALESCE(n.valid_from, '0001-01-01'::date) <= m.played_on) AND (COALESCE(n.valid_to, '9999-12-31'::date) > m.played_on)) THEN 0
                    ELSE 1
                END,
                CASE
                    WHEN (n.valid_from IS NULL) THEN 0
                    ELSE 1
                END, n.valid_from DESC
         LIMIT 1), (( SELECT l.label
           FROM v_team_roster_label l
          WHERE (l.team_id = m.blue_team_id)))::character varying) AS blue_team_name,
    COALESCE(( SELECT n.name
           FROM team_names n
          WHERE (n.team_id = m.orange_team_id)
          ORDER BY
                CASE
                    WHEN ((COALESCE(n.valid_from, '0001-01-01'::date) <= m.played_on) AND (COALESCE(n.valid_to, '9999-12-31'::date) > m.played_on)) THEN 0
                    ELSE 1
                END,
                CASE
                    WHEN (n.valid_from IS NULL) THEN 0
                    ELSE 1
                END, n.valid_from DESC
         LIMIT 1), (( SELECT l.label
           FROM v_team_roster_label l
          WHERE (l.team_id = m.orange_team_id)))::character varying) AS orange_team_name,
    blue_score,
    orange_score,
    blue_led,
    orange_led,
    went_overtime,
    is_final,
    notes,
    image_asset_id,
    ingestion_source,
    external_match_id,
    created_at,
    (date_trunc('week'::text, (played_on)::timestamp with time zone))::date AS week_start,
    (date_trunc('quarter'::text, (played_on)::timestamp with time zone))::date AS quarter_start,
    (date_trunc('year'::text, (played_on)::timestamp with time zone))::date AS year_start,
        CASE
            WHEN (blue_score > orange_score) THEN 'BLUE'::text
            WHEN (orange_score > blue_score) THEN 'ORANGE'::text
            ELSE 'DRAW'::text
        END AS winning_side,
        CASE
            WHEN ((blue_score = 0) AND (orange_score > 0)) THEN 'BLUE'::text
            WHEN ((orange_score = 0) AND (blue_score > 0)) THEN 'ORANGE'::text
            ELSE NULL::text
        END AS rosca_side,
        CASE
            WHEN ((blue_score > orange_score) AND orange_led) THEN 'ORANGE'::text
            WHEN ((orange_score > blue_score) AND blue_led) THEN 'BLUE'::text
            ELSE NULL::text
        END AS mazapan_side
   FROM matches m
  WHERE m.deleted_at IS NULL;

CREATE OR REPLACE VIEW v_team_match_roster AS
SELECT
        CASE mps.side
            WHEN 'BLUE'::text THEN m.blue_team_id
            ELSE m.orange_team_id
        END AS team_id,
    mps.match_id,
    mps.player_id
   FROM ((match_player_stats mps
     JOIN matches m ON ((m.id = mps.match_id)))
     JOIN players pl ON (((pl.id = mps.player_id) AND (NOT pl.is_bot))))
  WHERE (
        CASE mps.side
            WHEN 'BLUE'::text THEN m.blue_team_id
            ELSE m.orange_team_id
        END IS NOT NULL AND m.deleted_at IS NULL);

CREATE OR REPLACE VIEW v_player_championship_weekly AS
WITH weeks AS (
         SELECT DISTINCT (date_trunc('week'::text, (championships.won_on)::timestamp with time zone))::date AS week_start
           FROM championships
        ), won AS (
         SELECT cr.player_id,
            (date_trunc('week'::text, (c.won_on)::timestamp with time zone))::date AS week_start
           FROM (championship_roster cr
             JOIN championships c ON ((c.id = cr.championship_id)))
        ), played AS (
         SELECT DISTINCT mps.player_id,
            (date_trunc('week'::text, (m.played_on)::timestamp with time zone))::date AS week_start
           FROM ((match_player_stats mps
             JOIN matches m ON ((m.id = mps.match_id)))
             JOIN players pl ON (((pl.id = mps.player_id) AND (NOT pl.is_bot))))
          WHERE (m.is_final AND (m.deleted_at IS NULL) AND ((date_trunc('week'::text, (m.played_on)::timestamp with time zone))::date IN ( SELECT weeks.week_start
                   FROM weeks)))
        ), everyone AS (
         SELECT won.player_id,
            won.week_start
           FROM won
        UNION
         SELECT played.player_id,
            played.week_start
           FROM played
        )
 SELECT player_id,
    week_start,
        CASE
            WHEN (EXISTS ( SELECT 1
               FROM won w
              WHERE ((w.player_id = e.player_id) AND (w.week_start = e.week_start)))) THEN 'WIN'::text
            ELSE 'LOSS'::text
        END AS result
   FROM everyone e;
