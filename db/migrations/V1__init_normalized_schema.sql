-- V1: normalized (3NF) schema. Replaces legacy SQLite tables:
--   matches.players / matches.myStats (JSON text)  -> match_player_stats
--   championships.j1..j4                           -> championship_roster
--   historical_players_* / historical_teams_*      -> views (v_player_totals, v_team_totals, ...)
--   pending_matches                                -> pending_match_uploads
-- Never edit once shared; add V2__..., V3__... instead.
--
-- Metric definitions (all derived in views, never stored):
--   win / loss / draw   final score
--   rosca (donut)       the team finished with 0 goals; recorded for the team and for each of its players (a player at 0 goals on a team that scored is NOT a rosca)
--   super rosca         every stat of every player on the team is 0 on the end screen
--   mazapan             team led at some point and still lost (needs matches.*_led flags)
--   comeback win        won after the opponent had led (mirror of mazapan)
--   week / quarter / year   date_trunc on played_on (weeks start Monday)
--   final               "la final final": the last match of a session (matches.is_final). Its winner is crowned:
--                       a championships row is created, and the team gets a name / logo if it has none yet.
--   unnamed team        a team identity with no team_names row (a recurring player combination nobody named yet);
--                       it still accumulates stats. team_label() shows its roster instead of a name.
--   bot                 a player row with is_bot = true. Bots are tracked as individuals but are NOT part of a team:
--                       team identity, rosters, labels and championship rosters ignore them, so
--                       {A, B, bot X} and {A, B, bot Y} are the same team. Bot stats stay in match_player_stats.
--   classic stats       points (the in-game Score column), goals, assists, saves, shots (+ own_goals, mvp) per player per match
--   mazapan             entered by hand (matches.blue_led / orange_led); it can never be computed from the score.

CREATE EXTENSION IF NOT EXISTS btree_gist;

-- ---------- reference data ----------
CREATE TABLE game_modes (
    id   SMALLSERIAL PRIMARY KEY,
    code VARCHAR(30) NOT NULL UNIQUE          -- e.g. '3V3', '2V2', 'UNKNOWN'
);
INSERT INTO game_modes (code) VALUES ('UNKNOWN');

CREATE TABLE ingestion_sources (
    code VARCHAR(30) PRIMARY KEY               -- MANUAL, SCREENSHOT, LEGACY_SQLITE, BAKKESMOD, BALLCHASING
);
INSERT INTO ingestion_sources (code) VALUES
    ('MANUAL'), ('SCREENSHOT'), ('LEGACY_SQLITE'), ('LEGACY_SQLSERVER'), ('BAKKESMOD'), ('BALLCHASING');

CREATE TABLE roles (
    code VARCHAR(20) PRIMARY KEY               -- ADMIN, EDITOR, VIEWER (dormant until auth enabled)
);
INSERT INTO roles (code) VALUES ('ADMIN'), ('EDITOR'), ('VIEWER');

-- Where image bytes live. Rows in `assets` say which provider + key; the app resolves it to a URL.
--   LOCAL = folder on the server (key = relative path), URL = any external link (Google Drive share, CDN, ...),
--   S3    = object storage (key = object key). Moving to another provider = update assets rows
--   (see AssetMigrationService); no other table changes.
CREATE TABLE storage_providers (
    code VARCHAR(20) PRIMARY KEY
);
INSERT INTO storage_providers (code) VALUES ('LOCAL'), ('URL'), ('S3');

CREATE TABLE assets (
    id            BIGSERIAL PRIMARY KEY,
    provider_code VARCHAR(20)  NOT NULL REFERENCES storage_providers(code),
    storage_key   VARCHAR(1000) NOT NULL,
    content_type  VARCHAR(100),
    size_bytes    BIGINT CHECK (size_bytes >= 0),
    sha256        VARCHAR(64),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (provider_code, storage_key)
);
CREATE INDEX idx_assets_sha256 ON assets (sha256);

-- Rocket League bots have fixed names. Any player created with one of these names is a bot automatically.
-- Starts empty; fill via POST /api/v1/admin/bots or a later migration (V2__seed_bot_names.sql).
CREATE TABLE known_bot_names (
    id         BIGSERIAL PRIMARY KEY,
    name       VARCHAR(100) NOT NULL,
    created_at TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    CONSTRAINT known_bot_names_not_blank CHECK (btrim(name) <> '')
);
CREATE UNIQUE INDEX uq_known_bot_names_ci ON known_bot_names (lower(name));

CREATE TABLE logo_kinds (
    code VARCHAR(20) PRIMARY KEY               -- every team should always have an active LOGO and SCENE; *_ALT kinds hold alternates
);
INSERT INTO logo_kinds (code) VALUES ('LOGO'), ('SCENE'), ('LOGO_ALT'), ('SCENE_ALT');   -- *_ALT = the alternate (second) logo / scene of a team

-- ---------- players ----------
CREATE TABLE players (
    id                   BIGSERIAL PRIMARY KEY,
    name                 VARCHAR(100) NOT NULL,
    platform             VARCHAR(30),
    external_platform_id VARCHAR(100),
    is_active            BOOLEAN     NOT NULL DEFAULT TRUE,
    is_bot               BOOLEAN     NOT NULL DEFAULT FALSE,   -- AI bot: tracked alone, never part of a team
    created_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT players_name_not_blank CHECK (btrim(name) <> '')
);
CREATE UNIQUE INDEX uq_players_name_ci ON players (lower(name));

-- ---------- teams: identity, names over time, logos over time ----------
CREATE TABLE teams (
    id         BIGSERIAL PRIMARY KEY,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- A team can be renamed any number of times. NULL valid_from / valid_to = unbounded.
CREATE TABLE team_names (
    id         BIGSERIAL PRIMARY KEY,
    team_id    BIGINT       NOT NULL REFERENCES teams(id) ON DELETE CASCADE,
    name       VARCHAR(100) NOT NULL,
    valid_from DATE,
    valid_to   DATE,                                  -- exclusive
    created_at TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    CONSTRAINT team_names_not_blank CHECK (btrim(name) <> ''),
    CONSTRAINT team_names_range CHECK (valid_to IS NULL OR valid_from IS NULL OR valid_to > valid_from),
    -- one name per team at a time
    CONSTRAINT team_names_no_overlap_per_team
        EXCLUDE USING gist (team_id WITH =, daterange(valid_from, valid_to, '[)') WITH &&),
    -- a name can be reused later (or by another team) only after its previous period ended
    CONSTRAINT team_names_no_overlap_per_name
        EXCLUDE USING gist (lower(name) WITH =, daterange(valid_from, valid_to, '[)') WITH &&)
);
CREATE INDEX idx_team_names_team ON team_names (team_id, valid_from);

-- Several logos per team over time. Per kind, periods cannot overlap.
CREATE TABLE team_logos (
    id         BIGSERIAL PRIMARY KEY,
    team_id    BIGINT       NOT NULL REFERENCES teams(id) ON DELETE CASCADE,
    kind_code  VARCHAR(20)  NOT NULL REFERENCES logo_kinds(code),
    asset_id   BIGINT       NOT NULL REFERENCES assets(id),
    description TEXT,
    valid_from DATE,
    valid_to   DATE,                                  -- exclusive
    created_at TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    CONSTRAINT team_logos_range CHECK (valid_to IS NULL OR valid_from IS NULL OR valid_to > valid_from),
    CONSTRAINT team_logos_no_overlap
        EXCLUDE USING gist (team_id WITH =, kind_code WITH =, daterange(valid_from, valid_to, '[)') WITH &&)
);

-- name of a team on a given date (falls back to its most recent name)
CREATE FUNCTION team_name_on(p_team_id BIGINT, p_on DATE) RETURNS VARCHAR AS $$
    SELECT name FROM team_names
    WHERE team_id = p_team_id
    ORDER BY (COALESCE(valid_from, DATE '-infinity') <= p_on AND COALESCE(valid_to, DATE 'infinity') > p_on) DESC,
             valid_from DESC NULLS FIRST
    LIMIT 1
$$ LANGUAGE sql STABLE;

-- ---------- matches ----------
-- winner, rosca, mazapan are NOT stored (derivable): see v_match_results.
-- team rosters are NOT stored (derivable from match_player_stats): see v_team_match_roster.
CREATE TABLE matches (
    id                BIGSERIAL PRIMARY KEY,
    legacy_sqlite_id  BIGINT UNIQUE,
    played_on         DATE        NOT NULL,        -- session date; week/quarter/year derive from it
    played_at         TIMESTAMPTZ,                 -- exact time when known (replay / screenshot metadata)
    game_mode_id      SMALLINT    NOT NULL REFERENCES game_modes(id),
    blue_team_id      BIGINT REFERENCES teams(id),
    orange_team_id    BIGINT REFERENCES teams(id),
    blue_score        INT         NOT NULL CHECK (blue_score >= 0),
    orange_score      INT         NOT NULL CHECK (orange_score >= 0),
    -- facts only a human / replay can tell (NULL = unknown). Needed for "mazapan".
    blue_led          BOOLEAN,                     -- blue was ahead at some point
    orange_led        BOOLEAN,                     -- orange was ahead at some point
    went_overtime     BOOLEAN,
    is_final          BOOLEAN     NOT NULL DEFAULT FALSE,   -- la final final of the session
    notes             TEXT,
    image_asset_id    BIGINT REFERENCES assets(id),   -- end-of-match screenshot
    ingestion_source  VARCHAR(30) NOT NULL DEFAULT 'MANUAL' REFERENCES ingestion_sources(code),
    external_match_id VARCHAR(150) UNIQUE,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    -- a final has a winner
    CONSTRAINT matches_final_not_draw CHECK (NOT is_final OR blue_score <> orange_score),
    -- the winner was ahead at the end, so a manual "was ahead" flag cannot say otherwise
    CONSTRAINT matches_led_consistent CHECK (
        NOT (blue_score > orange_score AND blue_led   IS FALSE) AND
        NOT (orange_score > blue_score AND orange_led IS FALSE))
);
CREATE INDEX idx_matches_played_on ON matches (played_on, id);
CREATE INDEX idx_matches_final ON matches (played_on) WHERE is_final;
CREATE INDEX idx_matches_blue_team ON matches (blue_team_id);
CREATE INDEX idx_matches_orange_team ON matches (orange_team_id);

CREATE TABLE match_player_stats (
    match_id  BIGINT      NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
    player_id BIGINT      NOT NULL REFERENCES players(id) ON DELETE RESTRICT,
    side      VARCHAR(6)  NOT NULL CHECK (side IN ('BLUE', 'ORANGE')),
    points    INT         NOT NULL DEFAULT 0 CHECK (points  >= 0),
    goals     INT         NOT NULL DEFAULT 0 CHECK (goals   >= 0),
    assists   INT         NOT NULL DEFAULT 0 CHECK (assists >= 0),
    saves     INT         NOT NULL DEFAULT 0 CHECK (saves   >= 0),
    shots     INT         NOT NULL DEFAULT 0 CHECK (shots   >= 0),
    own_goals INT         NOT NULL DEFAULT 0 CHECK (own_goals >= 0),
    mvp       BOOLEAN     NOT NULL DEFAULT FALSE,
    PRIMARY KEY (match_id, player_id)
);
CREATE INDEX idx_mps_player ON match_player_stats (player_id);
-- NOTE: "one MVP per match" is intentionally NOT enforced: legacy data may hold ties.
-- Enable later (V2) once the migration report shows no violations:
--   CREATE UNIQUE INDEX uq_mps_one_mvp_per_match ON match_player_stats (match_id) WHERE mvp;

-- ---------- championships ----------
CREATE TABLE championships (
    id               BIGSERIAL PRIMARY KEY,
    legacy_sqlite_id BIGINT UNIQUE,
    won_on           DATE   NOT NULL,
    team_id          BIGINT NOT NULL REFERENCES teams(id),
    match_id         BIGINT REFERENCES matches(id) ON DELETE SET NULL,
    notes            TEXT,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- one title per final match
CREATE UNIQUE INDEX uq_championships_match ON championships (match_id) WHERE match_id IS NOT NULL;

CREATE TABLE championship_roster (
    championship_id BIGINT NOT NULL REFERENCES championships(id) ON DELETE CASCADE,
    player_id       BIGINT NOT NULL REFERENCES players(id) ON DELETE RESTRICT,
    PRIMARY KEY (championship_id, player_id)
);

-- ---------- screenshot queue (phase 3) ----------
CREATE TABLE pending_match_uploads (
    id                 BIGSERIAL PRIMARY KEY,
    legacy_sqlite_id   BIGINT UNIQUE,
    uploaded_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    match_date         DATE        NOT NULL,
    image_asset_id     BIGINT       NOT NULL REFERENCES assets(id),
    notes              TEXT,
    status             VARCHAR(20) NOT NULL DEFAULT 'PENDING'
                       CHECK (status IN ('PENDING', 'OCR_READY', 'COMPLETED', 'DISCARDED')),
    extracted_payload  JSONB,
    resulting_match_id BIGINT REFERENCES matches(id) ON DELETE SET NULL
);

-- ---------- dormant auth (activated by APP_AUTH_ENABLED=true) ----------
CREATE TABLE app_users (
    id            BIGSERIAL PRIMARY KEY,
    username      VARCHAR(80)  NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    player_id     BIGINT REFERENCES players(id) ON DELETE SET NULL,
    created_at    TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE TABLE user_roles (
    user_id   BIGINT      NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
    role_code VARCHAR(20) NOT NULL REFERENCES roles(code),
    PRIMARY KEY (user_id, role_code)
);

-- ---------- change tracking ----------
-- Every insert/update/delete on the tables below is recorded with before/after JSON.
-- The app sets `set_config('app.actor', '<who>', true)` per transaction when it knows the user.
CREATE TABLE audit_log (
    id         BIGSERIAL PRIMARY KEY,
    table_name VARCHAR(63) NOT NULL,
    row_pk     VARCHAR(100) NOT NULL,
    action     VARCHAR(6)  NOT NULL CHECK (action IN ('INSERT', 'UPDATE', 'DELETE')),
    changed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    changed_by VARCHAR(100),
    old_data   JSONB,
    new_data   JSONB
);
CREATE INDEX idx_audit_row ON audit_log (table_name, row_pk, changed_at);
CREATE INDEX idx_audit_time ON audit_log (changed_at);

CREATE FUNCTION audit_row() RETURNS trigger AS $$
DECLARE
    j  jsonb := CASE WHEN TG_OP = 'DELETE' THEN to_jsonb(OLD) ELSE to_jsonb(NEW) END;
    pk text  := '';
    i  int;
BEGIN
    FOR i IN 0 .. TG_NARGS - 1 LOOP
        pk := pk || CASE WHEN i > 0 THEN ',' ELSE '' END || COALESCE(j ->> TG_ARGV[i], '');
    END LOOP;
    INSERT INTO audit_log (table_name, row_pk, action, changed_by, old_data, new_data)
    VALUES (TG_TABLE_NAME, pk, TG_OP, NULLIF(current_setting('app.actor', true), ''),
            CASE WHEN TG_OP IN ('UPDATE', 'DELETE') THEN to_jsonb(OLD) END,
            CASE WHEN TG_OP IN ('INSERT', 'UPDATE') THEN to_jsonb(NEW) END);
    RETURN NULL;
END
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_audit_players            AFTER INSERT OR UPDATE OR DELETE ON players             FOR EACH ROW EXECUTE FUNCTION audit_row('id');
CREATE TRIGGER trg_audit_teams              AFTER INSERT OR UPDATE OR DELETE ON teams               FOR EACH ROW EXECUTE FUNCTION audit_row('id');
CREATE TRIGGER trg_audit_team_names         AFTER INSERT OR UPDATE OR DELETE ON team_names          FOR EACH ROW EXECUTE FUNCTION audit_row('id');
CREATE TRIGGER trg_audit_team_logos         AFTER INSERT OR UPDATE OR DELETE ON team_logos          FOR EACH ROW EXECUTE FUNCTION audit_row('id');
CREATE TRIGGER trg_audit_assets             AFTER INSERT OR UPDATE OR DELETE ON assets              FOR EACH ROW EXECUTE FUNCTION audit_row('id');
CREATE TRIGGER trg_audit_matches            AFTER INSERT OR UPDATE OR DELETE ON matches             FOR EACH ROW EXECUTE FUNCTION audit_row('id');
CREATE TRIGGER trg_audit_match_player_stats AFTER INSERT OR UPDATE OR DELETE ON match_player_stats  FOR EACH ROW EXECUTE FUNCTION audit_row('match_id', 'player_id');
CREATE TRIGGER trg_audit_championships      AFTER INSERT OR UPDATE OR DELETE ON championships       FOR EACH ROW EXECUTE FUNCTION audit_row('id');
CREATE TRIGGER trg_audit_champ_roster       AFTER INSERT OR UPDATE OR DELETE ON championship_roster FOR EACH ROW EXECUTE FUNCTION audit_row('championship_id', 'player_id');

-- =====================================================================
-- Derived views (replace historical_* summary tables). Nothing below stores data.
-- =====================================================================

-- team lineup per match, derived
CREATE VIEW v_team_match_roster AS
SELECT CASE mps.side WHEN 'BLUE' THEN m.blue_team_id ELSE m.orange_team_id END AS team_id,
       mps.match_id, mps.player_id
FROM match_player_stats mps
JOIN matches m ON m.id = mps.match_id
JOIN players pl ON pl.id = mps.player_id AND NOT pl.is_bot      -- bots are not team members
WHERE CASE mps.side WHEN 'BLUE' THEN m.blue_team_id ELSE m.orange_team_id END IS NOT NULL;

-- Display name of a team on a date: its name, or for a team nobody named yet the roster of its latest match.
CREATE FUNCTION team_label(p_team_id BIGINT, p_on DATE) RETURNS VARCHAR AS $$
    SELECT COALESCE(
        team_name_on(p_team_id, p_on),
        (SELECT string_agg(p.name, ' / ' ORDER BY p.name)
           FROM v_team_match_roster r JOIN players p ON p.id = r.player_id
          WHERE r.team_id = p_team_id
            AND r.match_id = (SELECT MAX(match_id) FROM v_team_match_roster WHERE team_id = p_team_id)))
$$ LANGUAGE sql STABLE;

-- one row per match with derived winner / rosca / mazapan and calendar buckets
CREATE VIEW v_match_results AS
SELECT m.id, m.legacy_sqlite_id, m.played_on, m.played_at, m.game_mode_id,
       m.blue_team_id, m.orange_team_id,
       team_label(m.blue_team_id,   m.played_on) AS blue_team_name,
       team_label(m.orange_team_id, m.played_on) AS orange_team_name,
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

-- one row per player per match
CREATE VIEW v_player_match_results AS
WITH side_totals AS (
    SELECT match_id, side, SUM(points + goals + assists + saves + shots) AS total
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

-- one row per team per match. Summed stats count the team's human players only (bots are not team members);
-- super_rosca looks at everybody on that side of the end screen, bots included.
CREATE VIEW v_team_match_results AS
WITH side_stats AS (
    SELECT mps.match_id, mps.side,
           SUM(mps.points) AS points, SUM(mps.goals) AS goals, SUM(mps.assists) AS assists,
           SUM(mps.saves) AS saves, SUM(mps.shots) AS shots, SUM(mps.own_goals) AS own_goals
    FROM match_player_stats mps JOIN players pl ON pl.id = mps.player_id AND NOT pl.is_bot
    GROUP BY mps.match_id, mps.side
),
screen_totals AS (
    SELECT match_id, side, SUM(points + goals + assists + saves + shots) AS total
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

-- ---------- championships, weekly ----------
-- A "championship week" is a week with a row in championships. A player took part when listed in the
-- winning roster or when appearing in a match flagged is_final that week; winners WIN, others LOSS.
CREATE VIEW v_player_championship_weekly AS
WITH weeks AS (
    SELECT DISTINCT date_trunc('week', won_on)::date AS week_start FROM championships
),
won AS (
    SELECT cr.player_id, date_trunc('week', c.won_on)::date AS week_start
    FROM championship_roster cr JOIN championships c ON c.id = cr.championship_id
),
played AS (
    SELECT DISTINCT mps.player_id, date_trunc('week', m.played_on)::date AS week_start
    FROM match_player_stats mps JOIN matches m ON m.id = mps.match_id
    JOIN players pl ON pl.id = mps.player_id AND NOT pl.is_bot
    WHERE m.is_final AND date_trunc('week', m.played_on)::date IN (SELECT week_start FROM weeks)
),
everyone AS (
    SELECT player_id, week_start FROM won UNION SELECT player_id, week_start FROM played
)
SELECT e.player_id, e.week_start,
       CASE WHEN EXISTS (SELECT 1 FROM won w WHERE w.player_id = e.player_id AND w.week_start = e.week_start)
            THEN 'WIN' ELSE 'LOSS' END AS result
FROM everyone e;

-- longest consecutive championship-week streaks (weeks the player did not take part are skipped)
CREATE VIEW v_player_championship_streaks AS
WITH numbered AS (
    SELECT player_id, week_start, result,
           ROW_NUMBER() OVER (PARTITION BY player_id ORDER BY week_start)
         - ROW_NUMBER() OVER (PARTITION BY player_id, result ORDER BY week_start) AS grp
    FROM v_player_championship_weekly
),
runs AS (
    SELECT player_id, result, COUNT(*) AS len FROM numbered GROUP BY player_id, result, grp
)
SELECT player_id,
       COALESCE(MAX(len) FILTER (WHERE result = 'WIN'), 0)  AS longest_championship_win_streak,
       COALESCE(MAX(len) FILTER (WHERE result = 'LOSS'), 0) AS longest_championship_loss_streak
FROM runs GROUP BY player_id;

-- ---------- totals ----------
CREATE VIEW v_player_totals AS
SELECT p.id AS player_id, p.name, p.is_bot,
       COUNT(*)                                  AS matches_played,
       COUNT(*) FILTER (WHERE v.result = 'WIN')  AS wins,
       COUNT(*) FILTER (WHERE v.result = 'LOSS') AS losses,
       COUNT(*) FILTER (WHERE v.result = 'DRAW') AS draws,
       SUM(v.points) AS points, SUM(v.goals) AS goals, SUM(v.assists) AS assists, SUM(v.saves) AS saves,
       SUM(v.shots) AS shots, SUM(v.own_goals) AS own_goals,
       COUNT(*) FILTER (WHERE v.mvp)          AS mvp,
       COUNT(*) FILTER (WHERE v.rosca)        AS roscas,
       COUNT(*) FILTER (WHERE v.super_rosca)  AS super_roscas,
       COUNT(*) FILTER (WHERE v.mazapan)      AS mazapans,
       COUNT(*) FILTER (WHERE v.comeback_win) AS comeback_wins,
       (SELECT COUNT(*) FROM championship_roster cr WHERE cr.player_id = p.id) AS championships
FROM players p
JOIN v_player_match_results v ON v.player_id = p.id
GROUP BY p.id, p.name, p.is_bot;

CREATE VIEW v_team_totals AS
SELECT t.id AS team_id, team_label(t.id, CURRENT_DATE) AS name,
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

-- ---------- per period (WEEK / QUARTER / YEAR) + change vs previous active period ----------
CREATE VIEW v_player_period_stats AS
SELECT v.player_id, v.is_bot, per.period_type, per.period_start,
       COUNT(*)                                  AS matches_played,
       COUNT(*) FILTER (WHERE v.result = 'WIN')  AS wins,
       COUNT(*) FILTER (WHERE v.result = 'LOSS') AS losses,
       COUNT(*) FILTER (WHERE v.result = 'DRAW') AS draws,
       SUM(v.points) AS points, SUM(v.goals) AS goals, SUM(v.assists) AS assists, SUM(v.saves) AS saves,
       SUM(v.shots) AS shots, SUM(v.own_goals) AS own_goals,
       COUNT(*) FILTER (WHERE v.mvp)          AS mvp,
       COUNT(*) FILTER (WHERE v.rosca)        AS roscas,
       COUNT(*) FILTER (WHERE v.super_rosca)  AS super_roscas,
       COUNT(*) FILTER (WHERE v.mazapan)      AS mazapans,
       COUNT(*) FILTER (WHERE v.comeback_win) AS comeback_wins
FROM v_player_match_results v
CROSS JOIN LATERAL (VALUES ('WEEK', v.week_start), ('QUARTER', v.quarter_start), ('YEAR', v.year_start))
       AS per(period_type, period_start)
GROUP BY v.player_id, v.is_bot, per.period_type, per.period_start;

CREATE VIEW v_player_period_diff AS
SELECT s.*,
       s.wins      - LAG(s.wins)      OVER w AS wins_delta,
       s.losses    - LAG(s.losses)    OVER w AS losses_delta,
       s.points    - LAG(s.points)    OVER w AS points_delta,
       s.goals     - LAG(s.goals)     OVER w AS goals_delta,
       s.assists   - LAG(s.assists)   OVER w AS assists_delta,
       s.saves     - LAG(s.saves)     OVER w AS saves_delta,
       s.shots     - LAG(s.shots)     OVER w AS shots_delta,
       s.own_goals - LAG(s.own_goals) OVER w AS own_goals_delta,
       s.mvp       - LAG(s.mvp)       OVER w AS mvp_delta,
       s.roscas    - LAG(s.roscas)    OVER w AS roscas_delta,
       s.mazapans  - LAG(s.mazapans)  OVER w AS mazapans_delta
FROM v_player_period_stats s
WINDOW w AS (PARTITION BY s.player_id, s.period_type ORDER BY s.period_start);

CREATE VIEW v_team_period_stats AS
SELECT v.team_id, per.period_type, per.period_start,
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
       COUNT(*) FILTER (WHERE v.comeback_win) AS comeback_wins
FROM v_team_match_results v
CROSS JOIN LATERAL (VALUES ('WEEK', v.week_start), ('QUARTER', v.quarter_start), ('YEAR', v.year_start))
       AS per(period_type, period_start)
GROUP BY v.team_id, per.period_type, per.period_start;

CREATE VIEW v_team_period_diff AS
SELECT s.*,
       s.wins      - LAG(s.wins)      OVER w AS wins_delta,
       s.losses    - LAG(s.losses)    OVER w AS losses_delta,
       s.goals_for - LAG(s.goals_for) OVER w AS goals_for_delta,
       s.points    - LAG(s.points)    OVER w AS points_delta,
       s.assists   - LAG(s.assists)   OVER w AS assists_delta,
       s.saves     - LAG(s.saves)     OVER w AS saves_delta,
       s.shots     - LAG(s.shots)     OVER w AS shots_delta,
       s.own_goals - LAG(s.own_goals) OVER w AS own_goals_delta,
       s.roscas    - LAG(s.roscas)    OVER w AS roscas_delta,
       s.mazapans  - LAG(s.mazapans)  OVER w AS mazapans_delta
FROM v_team_period_stats s
WINDOW w AS (PARTITION BY s.team_id, s.period_type ORDER BY s.period_start);

-- ---------- team presentation ----------
CREATE VIEW v_team_current AS
SELECT t.id AS team_id,
       team_label(t.id, CURRENT_DATE) AS name,
       EXISTS (SELECT 1 FROM team_names n WHERE n.team_id = t.id) AS has_name,
       (SELECT l.asset_id FROM team_logos l WHERE l.team_id = t.id AND l.kind_code = 'LOGO'
         AND COALESCE(l.valid_to, DATE 'infinity') > CURRENT_DATE
         ORDER BY l.valid_from DESC NULLS LAST LIMIT 1) AS logo_asset_id,
       (SELECT l.asset_id FROM team_logos l WHERE l.team_id = t.id AND l.kind_code = 'SCENE'
         AND COALESCE(l.valid_to, DATE 'infinity') > CURRENT_DATE
         ORDER BY l.valid_from DESC NULLS LAST LIMIT 1) AS scene_asset_id
FROM teams t;

-- data-quality: teams that do not have both an active LOGO and an active SCENE
CREATE VIEW v_team_logo_gaps AS
SELECT t.id AS team_id, team_label(t.id, CURRENT_DATE) AS name, k.code AS missing_kind
FROM teams t CROSS JOIN logo_kinds k
WHERE k.code IN ('LOGO', 'SCENE') AND NOT EXISTS (SELECT 1 FROM team_logos l WHERE l.team_id = t.id AND l.kind_code = k.code
                  AND COALESCE(l.valid_to, DATE 'infinity') > CURRENT_DATE);

-- ---------- finals ("la final final") ----------
-- Everything below looks at is_final matches only.
CREATE VIEW v_team_final_stats AS
SELECT v.team_id, team_label(v.team_id, CURRENT_DATE) AS name,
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

CREATE VIEW v_player_final_stats AS
SELECT p.id AS player_id, p.name, p.is_bot,
       COUNT(*)                                  AS finals_played,
       COUNT(*) FILTER (WHERE v.result = 'WIN')  AS finals_won,
       COUNT(*) FILTER (WHERE v.result = 'LOSS') AS finals_lost,
       SUM(v.points) AS points, SUM(v.goals) AS goals, SUM(v.assists) AS assists, SUM(v.saves) AS saves,
       SUM(v.shots) AS shots, SUM(v.own_goals) AS own_goals,
       COUNT(*) FILTER (WHERE v.mvp)          AS mvp,
       COUNT(*) FILTER (WHERE v.rosca)        AS roscas,
       COUNT(*) FILTER (WHERE v.mazapan)      AS mazapans,
       MIN(v.played_on) AS first_final_on, MAX(v.played_on) AS last_final_on
FROM v_player_match_results v
JOIN players p ON p.id = v.player_id
WHERE v.is_final
GROUP BY p.id, p.name, p.is_bot;

-- champions whose team still has no name / logo / scene: the "crowning to-do" list
CREATE VIEW v_champions_incomplete AS
SELECT c.id AS championship_id, c.won_on, c.team_id, team_label(c.team_id, c.won_on) AS label,
       NOT EXISTS (SELECT 1 FROM team_names n WHERE n.team_id = c.team_id) AS needs_name,
       NOT EXISTS (SELECT 1 FROM team_logos l WHERE l.team_id = c.team_id AND l.kind_code = 'LOGO') AS needs_logo,
       NOT EXISTS (SELECT 1 FROM team_logos l WHERE l.team_id = c.team_id AND l.kind_code = 'SCENE') AS needs_scene
FROM championships c
WHERE NOT EXISTS (SELECT 1 FROM team_names n WHERE n.team_id = c.team_id)
   OR NOT EXISTS (SELECT 1 FROM team_logos l WHERE l.team_id = c.team_id AND l.kind_code = 'LOGO')
   OR NOT EXISTS (SELECT 1 FROM team_logos l WHERE l.team_id = c.team_id AND l.kind_code = 'SCENE');

-- =====================================================================================
-- Player skills (peer assessment), player logos, records
-- =====================================================================================

-- ---------- skills: what players are graded on, 0..5, kept as history ----------
CREATE TABLE skills (
    code        VARCHAR(30) PRIMARY KEY,
    name        VARCHAR(60) NOT NULL,
    description TEXT,
    sort_order  SMALLINT    NOT NULL
);
INSERT INTO skills (code, name, description, sort_order) VALUES
 ('FUNDAMENTOS',     'Fundamentos',     'Habilidades básicas: Reversa, salto sencillo, salto doble, derrape.', 1),
 ('PRECISION',       'Precisión',       'Certidumbre para darle al balón', 2),
 ('VUELO',           'Vuelo',           'Habilidad para volar en cualquier circunstancia', 3),
 ('DEMOLICION',      'Demolición',      'Destruir al oponente', 4),
 ('DEFENSA',         'Defensa',         'Desviar, bloquear, estorbar para evitar un posible gol, ya sea oponente o balón', 5),
 ('DEFINICION',      'Definición',      'Capacidad para finalizar una jugada en gol', 6),
 ('CAZAGOLEO',       'Cazagoleo',       'Posicionarse para esperar un rebote, identificar oportunidad de gol', 7),
 ('VENDEPATRIOTISMO','Vendepatriotismo','Capacidad de traicionar a tu propio equipo', 8),
 ('ASISTENCIAS',     'Asistencias',     'Centrar con intención, habilitar compañeros', 9);

-- one grade per player, skill and assessment date: re-grading later adds a row, history is kept
CREATE TABLE player_skill_ratings (
    id         BIGSERIAL PRIMARY KEY,
    player_id  BIGINT      NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    skill_code VARCHAR(30) NOT NULL REFERENCES skills(code),
    rating     SMALLINT    NOT NULL CHECK (rating BETWEEN 0 AND 5),
    rated_on   DATE        NOT NULL,
    notes      TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_player_skill_day UNIQUE (player_id, skill_code, rated_on)
);
CREATE INDEX idx_psr_player ON player_skill_ratings (player_id, rated_on);

CREATE VIEW v_player_skills_current AS
SELECT DISTINCT ON (player_id, skill_code) player_id, skill_code, rating, rated_on
FROM player_skill_ratings
ORDER BY player_id, skill_code, rated_on DESC;

-- ---------- player logos: representative image, can change over time ----------
CREATE TABLE player_logos (
    id         BIGSERIAL PRIMARY KEY,
    player_id  BIGINT       NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    kind_code  VARCHAR(20)  NOT NULL REFERENCES logo_kinds(code),
    asset_id   BIGINT       NOT NULL REFERENCES assets(id),
    description TEXT,
    valid_from DATE,
    valid_to   DATE,                                  -- exclusive
    created_at TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    CONSTRAINT player_logos_range CHECK (valid_to IS NULL OR valid_from IS NULL OR valid_to > valid_from),
    CONSTRAINT player_logos_no_overlap
        EXCLUDE USING gist (player_id WITH =, kind_code WITH =, daterange(valid_from, valid_to, '[)') WITH &&)
);

-- ---------- records ----------
-- source: DERIVED       computed from match data by v_record_current
--         NEEDS_DEFINITION  the data exists but the rule is ambiguous; confirm it, then it can be derived
--         NEEDS_DATA    not captured today (collisions, demolitions, ping, match length, goal speed)
CREATE TABLE record_definitions (
    code        VARCHAR(30) PRIMARY KEY,
    name        VARCHAR(60) NOT NULL,
    description TEXT        NOT NULL,
    unit        VARCHAR(20),
    source      VARCHAR(20) NOT NULL CHECK (source IN ('DERIVED', 'NEEDS_DEFINITION', 'NEEDS_DATA')),
    sort_order  SMALLINT    NOT NULL
);

-- hand-entered record claims (the old record sheet). For NEEDS_* records this is the only source;
-- for DERIVED ones it is the historical claim to compare against the computed value.
CREATE TABLE record_entries (
    id            BIGSERIAL PRIMARY KEY,
    record_code   VARCHAR(30) NOT NULL REFERENCES record_definitions(code),
    value_numeric NUMERIC,
    value_text    VARCHAR(40),
    holder_text   VARCHAR(200),
    player_id     BIGINT REFERENCES players(id),
    team_id       BIGINT REFERENCES teams(id),
    achieved_on   DATE,
    notes         TEXT,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT record_entries_has_value CHECK (value_numeric IS NOT NULL OR value_text IS NOT NULL)
);
CREATE INDEX idx_record_entries_code ON record_entries (record_code, created_at);

-- every candidate value per record, humans only (bots are never record holders).
-- "session" = played_on (the Thursday night; the ETL assigns matches after midnight to the night before).
CREATE VIEW v_record_candidates AS
WITH hm AS (
    SELECT * FROM v_player_match_results WHERE NOT is_bot
),
ses AS (
    SELECT player_id, played_on,
           COUNT(*) FILTER (WHERE result = 'WIN')  AS wins,
           COUNT(*) FILTER (WHERE result = 'LOSS') AS losses,
           SUM(goals) AS goals, SUM(own_goals) AS own_goals,
           COUNT(*) FILTER (WHERE rosca) AS roscas,
           COUNT(*) FILTER (WHERE mvp)   AS mvps
    FROM hm GROUP BY player_id, played_on
),
flagged AS (
    SELECT player_id, match_id, played_on,
           ROW_NUMBER() OVER (PARTITION BY player_id ORDER BY played_on, match_id)           AS rn,
           (result <> 'LOSS') AS unbeaten, (result = 'LOSS') AS lost
    FROM hm
),
unbeaten_runs AS (
    SELECT player_id, COUNT(*) AS len, MAX(played_on) AS ended_on FROM (
        SELECT *, rn - ROW_NUMBER() OVER (PARTITION BY player_id, unbeaten ORDER BY rn) AS grp FROM flagged) x
    WHERE unbeaten GROUP BY player_id, grp
),
losing_runs AS (
    SELECT player_id, COUNT(*) AS len, MAX(played_on) AS ended_on FROM (
        SELECT *, rn - ROW_NUMBER() OVER (PARTITION BY player_id, lost ORDER BY rn) AS grp FROM flagged) x
    WHERE lost GROUP BY player_id, grp
)
SELECT 'AS'::varchar AS record_code, player_id, match_id, goals::numeric AS value, played_on AS achieved_on FROM hm
UNION ALL SELECT 'PRESUMIDO', player_id, match_id, assists, played_on FROM hm
UNION ALL SELECT 'TRAIDOR', player_id, NULL, own_goals, played_on FROM ses
UNION ALL SELECT 'ROMPE_REDES', player_id, NULL, goals, played_on FROM ses
UNION ALL SELECT 'MVP', player_id, NULL, mvps, played_on FROM ses
UNION ALL SELECT 'VICTORIOUS', player_id, NULL, wins, played_on FROM ses
UNION ALL SELECT 'LOOOSER', player_id, NULL, losses, played_on FROM ses
UNION ALL SELECT 'SENOR_ROSCAS', player_id, NULL, roscas, played_on FROM ses
UNION ALL SELECT 'JUST_WIN_BABY', player_id, NULL, len, ended_on FROM unbeaten_runs
UNION ALL SELECT 'VOODOO_PEOPLE', player_id, NULL, len, ended_on FROM losing_runs
UNION ALL SELECT 'CHAMPION', player_id, NULL, longest_championship_win_streak, NULL FROM v_player_championship_streaks
UNION ALL SELECT 'CRUZ_AZUL', player_id, NULL, COUNT(*), MAX(played_on) FROM hm WHERE is_final AND result = 'LOSS' GROUP BY player_id
UNION ALL SELECT 'TOURNAMENT_CHAMPION', cr.player_id, NULL, COUNT(*), MAX(c.won_on)
          FROM championship_roster cr JOIN championships c ON c.id = cr.championship_id
          JOIN players p ON p.id = cr.player_id AND NOT p.is_bot GROUP BY cr.player_id
UNION ALL SELECT CASE gm.code WHEN '2V2' THEN 'SUPER_DUPLA' WHEN '3V3' THEN 'TRIPLE_THREAT' ELSE 'TODO_TERRENO' END,
          NULL, r.id, (r.blue_score + r.orange_score), r.played_on
          FROM v_match_results r JOIN game_modes gm ON gm.id = r.game_mode_id WHERE gm.code IN ('2V2', '3V3', '4V4');

-- the current holder(s) of each derived record (ties give several rows)
CREATE VIEW v_record_current AS
WITH ranked AS (
    SELECT *, RANK() OVER (PARTITION BY record_code ORDER BY value DESC) AS rk
    FROM v_record_candidates WHERE value > 0
)
SELECT record_code, player_id, match_id, value, MIN(achieved_on) AS achieved_on
FROM ranked WHERE rk = 1
GROUP BY record_code, player_id, match_id, value;

INSERT INTO record_definitions (code, name, description, unit, source, sort_order) VALUES
 ('AS',                 'As',                 'Goles individuales en un partido', 'goals', 'DERIVED', 1),
 ('PRESUMIDO',          'Presumido',          'Máximo de asistencias en un partido', 'assists', 'DERIVED', 2),
 ('ROMPE_REDES',        'Rompe Redes',        'Más goles en una sesión', 'goals', 'DERIVED', 3),
 ('MVP',                'MVP',                'Más MVP en una sesión', 'mvps', 'DERIVED', 4),
 ('TRAIDOR',            'Traidor',            'Autogoles en una sesión', 'own goals', 'DERIVED', 5),
 ('VICTORIOUS',         'Victorious',         'Máximo de victorias en una sesión', 'wins', 'DERIVED', 6),
 ('LOOOSER',            'Loooooser',          'Máximo de derrotas en una sesión', 'losses', 'DERIVED', 7),
 ('SENOR_ROSCAS',       'Señor de las roscas','Máximo número de roscas en una sesión', 'roscas', 'DERIVED', 8),
 ('JUST_WIN_BABY',      'Just Win Baby',      'Racha invicto (partidos sin perder, un empate no la rompe)', 'matches', 'DERIVED', 9),
 ('VOODOO_PEOPLE',      'Voodoo People',      'Racha perdedora', 'matches', 'DERIVED', 10),
 ('CHAMPION',           'Champion',           'Racha semanal de pertenecer al equipo ganador', 'weeks', 'DERIVED', 11),
 ('CRUZ_AZUL',          'Cruz Azul',          'Máximo de subcampeonatos (finales perdidas; el conteo del sheet no coincide con "perder la final de cada noche", falta fijar qué cuenta)', 'finals', 'NEEDS_DEFINITION', 12),
 ('TOURNAMENT_CHAMPION','Tournament Champion','Máximo ganador de torneos (el valor del sheet no coincide con los campeonatos semanales; falta fijar qué es un torneo)', 'titles', 'NEEDS_DEFINITION', 13),
 ('SUPER_DUPLA',        'Super dupla',        'Goles 2x2: más goles en un partido 2v2 (ambos equipos)', 'goals', 'DERIVED', 14),
 ('TRIPLE_THREAT',      'Triple threat',      'Goles 3x3: más goles en un partido 3v3 (ambos equipos)', 'goals', 'DERIVED', 15),
 ('TODO_TERRENO',       'Todo terreno',       'Goles 4x4: más goles en un partido 4v4 (ambos equipos)', 'goals', 'DERIVED', 16),
 ('SI_SI_YA_TE_VIMOS',  'Si si ya te vimos',  'Mínimo de partidos ganados (¿en una sesión? falta fijar cuántos partidos mínimo)', 'wins', 'NEEDS_DEFINITION', 17),
 ('CALIENTE',           'Caliente',           'Máximo de partidos con roscas (¿seguidos o en una sesión?)', 'matches', 'NEEDS_DEFINITION', 18),
 ('THE_SHADOW',         'The Shadow',         'Goles 3x3 no oficial (nadie recuerda quién fue)', 'goals', 'NEEDS_DATA', 19),
 ('BUMPER',             'Bumper',             'Choques en una sesión', 'collisions', 'NEEDS_DATA', 20),
 ('KILL_THEM_ALL',      'Kill them all',      'Demoliciones en un partido', 'demolitions', 'NEEDS_DATA', 21),
 ('ESTAS_AHI',          'Estas ahi?',         'Ping más grande', 'ms', 'NEEDS_DATA', 22),
 ('QUE_SIGA_LA_FIESTA', 'Que siga la fiesta', 'Partido más largo', 'mm:ss', 'NEEDS_DATA', 23),
 ('VENADO',             'Venado',             'Jugador más destruido (demolido) en un partido', 'times demolished', 'NEEDS_DATA', 24),
 ('LENTINA',            'Lentiña',            'Gol más lento', 'mph', 'NEEDS_DATA', 25),
 ('PRECOZ',             'Precoz',             'Gol más rápido', 'mph', 'NEEDS_DATA', 26);

CREATE TRIGGER trg_audit_skill_ratings AFTER INSERT OR UPDATE OR DELETE ON player_skill_ratings FOR EACH ROW EXECUTE FUNCTION audit_row('id');
CREATE TRIGGER trg_audit_player_logos  AFTER INSERT OR UPDATE OR DELETE ON player_logos          FOR EACH ROW EXECUTE FUNCTION audit_row('id');
CREATE TRIGGER trg_audit_record_entries AFTER INSERT OR UPDATE OR DELETE ON record_entries       FOR EACH ROW EXECUTE FUNCTION audit_row('id');

-- ---------- declared team members ----------
-- Rosters normally derive from matches (v_team_match_roster). A team that never played, or whose members are known
-- from outside the match data (a sheet), declares its members here. Humans only.
CREATE TABLE team_members (
    team_id   BIGINT NOT NULL REFERENCES teams(id) ON DELETE CASCADE,
    player_id BIGINT NOT NULL REFERENCES players(id),
    source    VARCHAR(30) NOT NULL DEFAULT 'MANUAL',
    PRIMARY KEY (team_id, player_id)
);
CREATE TRIGGER trg_audit_team_members AFTER INSERT OR UPDATE OR DELETE ON team_members FOR EACH ROW EXECUTE FUNCTION audit_row('team_id');

-- ---------- side tournaments ----------
-- One-day fun tournaments outside the main Thursday track. They do NOT track stats (format varies: 1v1, pairs, free
-- for all...), so nothing here links to matches. A tournament can offer several formats (e.g. Parejas / Individual).
CREATE TABLE tournament_formats (
    code VARCHAR(20) PRIMARY KEY,
    name VARCHAR(40) NOT NULL
);
INSERT INTO tournament_formats (code, name) VALUES
    ('INDIVIDUAL', 'Individual'), ('PAIRS', 'Parejas'), ('TEAMS', 'Equipos');

CREATE TABLE tournaments (
    id            BIGSERIAL PRIMARY KEY,
    name          VARCHAR(120) NOT NULL,
    challonge_url VARCHAR(300),
    organizer     VARCHAR(80),                 -- extra name column of the sheet (e.g. who ran it)
    rules         TEXT,                        -- free text: mode, settings, how it is played
    logo_asset_id BIGINT REFERENCES assets(id),
    held_on       DATE,                        -- unknown for the legacy ones
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE UNIQUE INDEX uq_tournaments_name ON tournaments (lower(name));

CREATE TABLE tournament_format_links (
    tournament_id BIGINT      NOT NULL REFERENCES tournaments(id) ON DELETE CASCADE,
    format_code   VARCHAR(20) NOT NULL REFERENCES tournament_formats(code),
    PRIMARY KEY (tournament_id, format_code)
);
CREATE TRIGGER trg_audit_tournaments       AFTER INSERT OR UPDATE OR DELETE ON tournaments             FOR EACH ROW EXECUTE FUNCTION audit_row('id');
CREATE TRIGGER trg_audit_tournament_links  AFTER INSERT OR UPDATE OR DELETE ON tournament_format_links FOR EACH ROW EXECUTE FUNCTION audit_row('tournament_id');
