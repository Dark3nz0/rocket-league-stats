-- V1: normalized (3NF) schema. Replaces legacy SQLite tables:
--   matches.players / matches.myStats (JSON text)  -> match_player_stats
--   championships.j1..j4                           -> championship_roster
--   historical_players_* / historical_teams_*      -> views (v_player_totals, ...)
--   pending_matches                                -> pending_match_uploads
-- Never edit once shared; add V2__..., V3__... instead.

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
    ('MANUAL'), ('SCREENSHOT'), ('LEGACY_SQLITE'), ('BAKKESMOD'), ('BALLCHASING');

CREATE TABLE roles (
    code VARCHAR(20) PRIMARY KEY               -- ADMIN, EDITOR, VIEWER (dormant until auth enabled)
);
INSERT INTO roles (code) VALUES ('ADMIN'), ('EDITOR'), ('VIEWER');

-- ---------- core entities ----------
CREATE TABLE players (
    id                   BIGSERIAL PRIMARY KEY,
    name                 VARCHAR(100) NOT NULL,
    platform             VARCHAR(30),
    external_platform_id VARCHAR(100),
    is_active            BOOLEAN     NOT NULL DEFAULT TRUE,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT players_name_not_blank CHECK (btrim(name) <> '')
);
CREATE UNIQUE INDEX uq_players_name_ci ON players (lower(name));

CREATE TABLE teams (
    id         BIGSERIAL PRIMARY KEY,
    name       VARCHAR(100) NOT NULL,
    created_at TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    CONSTRAINT teams_name_not_blank CHECK (btrim(name) <> '')
);
CREATE UNIQUE INDEX uq_teams_name_ci ON teams (lower(name));

-- ---------- matches ----------
-- winner is NOT stored (derivable from scores): see v_match_results.
-- team rosters are NOT stored (derivable from match_player_stats): see v_team_match_roster.
CREATE TABLE matches (
    id                BIGSERIAL PRIMARY KEY,
    legacy_sqlite_id  INT UNIQUE,
    played_on         DATE        NOT NULL,        -- session date (Thursday grouping)
    played_at         TIMESTAMPTZ,                 -- exact time when known (replay / screenshot metadata)
    game_mode_id      SMALLINT    NOT NULL REFERENCES game_modes(id),
    blue_team_id      BIGINT REFERENCES teams(id),
    orange_team_id    BIGINT REFERENCES teams(id),
    blue_score        INT         NOT NULL CHECK (blue_score >= 0),
    orange_score      INT         NOT NULL CHECK (orange_score >= 0),
    is_championship   BOOLEAN     NOT NULL DEFAULT FALSE,
    notes             TEXT,
    image_url         VARCHAR(500),
    ingestion_source  VARCHAR(30) NOT NULL DEFAULT 'MANUAL' REFERENCES ingestion_sources(code),
    external_match_id VARCHAR(150) UNIQUE,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_matches_played_on ON matches (played_on, id);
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
    rosca     BOOLEAN     NOT NULL DEFAULT FALSE,   -- group metric; default points = 0, manual override allowed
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
    legacy_sqlite_id INT UNIQUE,
    won_on           DATE   NOT NULL,
    team_id          BIGINT NOT NULL REFERENCES teams(id),
    match_id         BIGINT REFERENCES matches(id) ON DELETE SET NULL,
    notes            TEXT
);

CREATE TABLE championship_roster (
    championship_id BIGINT NOT NULL REFERENCES championships(id) ON DELETE CASCADE,
    player_id       BIGINT NOT NULL REFERENCES players(id) ON DELETE RESTRICT,
    PRIMARY KEY (championship_id, player_id)
);

-- ---------- screenshot queue (phase 3) ----------
CREATE TABLE pending_match_uploads (
    id                BIGSERIAL PRIMARY KEY,
    legacy_sqlite_id  INT UNIQUE,
    uploaded_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    match_date        DATE        NOT NULL,
    image_url         VARCHAR(500) NOT NULL,
    notes             TEXT,
    status            VARCHAR(20) NOT NULL DEFAULT 'PENDING'
                      CHECK (status IN ('PENDING', 'OCR_READY', 'COMPLETED', 'DISCARDED')),
    extracted_payload JSONB,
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

-- ---------- derived views (replace historical_* summary tables) ----------
CREATE VIEW v_match_results AS
SELECT m.*,
       CASE WHEN m.blue_score > m.orange_score THEN 'BLUE'
            WHEN m.orange_score > m.blue_score THEN 'ORANGE'
            ELSE 'DRAW' END AS winning_side
FROM matches m;

-- one row per player per match with win/loss/draw; ordered by (played_on, match_id) for streaks
CREATE VIEW v_player_match_results AS
SELECT mps.player_id, mps.match_id, r.played_on, r.is_championship, mps.side,
       mps.points, mps.goals, mps.assists, mps.saves, mps.shots, mps.own_goals, mps.rosca, mps.mvp,
       CASE WHEN r.winning_side = 'DRAW' THEN 'DRAW'
            WHEN r.winning_side = mps.side THEN 'WIN'
            ELSE 'LOSS' END AS result
FROM match_player_stats mps
JOIN v_match_results r ON r.id = mps.match_id;

-- team lineup per match, derived
CREATE VIEW v_team_match_roster AS
SELECT t.id AS team_id, mps.match_id, mps.player_id
FROM match_player_stats mps
JOIN matches m ON m.id = mps.match_id
JOIN teams t ON t.id = CASE mps.side WHEN 'BLUE' THEN m.blue_team_id ELSE m.orange_team_id END;

CREATE VIEW v_player_totals AS
SELECT p.id AS player_id, p.name,
       COUNT(*)                                        AS matches_played,
       COUNT(*) FILTER (WHERE v.result = 'WIN')        AS wins,
       COUNT(*) FILTER (WHERE v.result = 'LOSS')       AS losses,
       SUM(v.goals)                                    AS goals,
       SUM(v.assists)                                  AS assists,
       SUM(v.saves)                                    AS saves,
       SUM(v.own_goals)                                AS own_goals,
       COUNT(*) FILTER (WHERE v.mvp)                   AS mvp,
       COUNT(*) FILTER (WHERE v.rosca)                 AS roscas
FROM players p
JOIN v_player_match_results v ON v.player_id = p.id
GROUP BY p.id, p.name;
