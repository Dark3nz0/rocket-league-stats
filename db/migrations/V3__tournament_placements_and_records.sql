-- V3: side-tournament podiums and the last undefined records.
-- Cruz Azul and Tournament Champion come from side tournaments (no stats there), so they are counted from
-- tournament_placements, which is filled by hand through PUT /api/v1/tournaments/{id}/placements.
-- Si si ya te vimos = the LOWEST number of wins in one night (at least 1), awarded to the player (any team); ties give
-- several holders. Caliente is the older name of Señor de las roscas: a record can have several names (record_aliases).

ALTER TABLE record_definitions ADD COLUMN lowest_wins BOOLEAN NOT NULL DEFAULT FALSE;   -- the smallest value holds the record

CREATE TABLE record_aliases (
    record_code VARCHAR(30) NOT NULL REFERENCES record_definitions(code) ON DELETE CASCADE,
    alias       VARCHAR(60) NOT NULL,
    PRIMARY KEY (record_code, alias)
);
CREATE UNIQUE INDEX uq_record_aliases_alias ON record_aliases (lower(alias));

CREATE TABLE tournament_placements (
    id            BIGSERIAL PRIMARY KEY,
    tournament_id BIGINT   NOT NULL REFERENCES tournaments(id) ON DELETE CASCADE,
    place         SMALLINT NOT NULL CHECK (place BETWEEN 1 AND 3),
    player_id     BIGINT   NOT NULL REFERENCES players(id),
    team_name     VARCHAR(100),
    UNIQUE (tournament_id, place, player_id)
);
CREATE INDEX idx_tournament_placements_player ON tournament_placements (player_id, place);
CREATE TRIGGER trg_audit_tournament_placements AFTER INSERT OR UPDATE OR DELETE ON tournament_placements
    FOR EACH ROW EXECUTE FUNCTION audit_row('id');

CREATE OR REPLACE VIEW v_record_candidates AS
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
UNION ALL SELECT 'SI_SI_YA_TE_VIMOS', player_id, NULL, wins, played_on FROM ses
UNION ALL SELECT CASE tp.place WHEN 1 THEN 'TOURNAMENT_CHAMPION' ELSE 'CRUZ_AZUL' END, tp.player_id, NULL, COUNT(*), MAX(t.held_on)
          FROM tournament_placements tp JOIN tournaments t ON t.id = tp.tournament_id
          JOIN players p ON p.id = tp.player_id AND NOT p.is_bot
          WHERE tp.place IN (1, 2) GROUP BY tp.place, tp.player_id
UNION ALL SELECT CASE gm.code WHEN '2V2' THEN 'SUPER_DUPLA' WHEN '3V3' THEN 'TRIPLE_THREAT' ELSE 'TODO_TERRENO' END,
          NULL, r.id, (r.blue_score + r.orange_score), r.played_on
          FROM v_match_results r JOIN game_modes gm ON gm.id = r.game_mode_id WHERE gm.code IN ('2V2', '3V3', '4V4');

UPDATE record_definitions SET source = 'DERIVED', lowest_wins = TRUE,
    description = 'Menos victorias en una sesión (noche, mínimo 1); se le da al jugador, sin importar el equipo'
    WHERE code = 'SI_SI_YA_TE_VIMOS';
-- Caliente is the same record as Señor de las roscas under its older name
UPDATE record_entries SET record_code = 'SENOR_ROSCAS' WHERE record_code = 'CALIENTE';
DELETE FROM record_definitions WHERE code = 'CALIENTE';
INSERT INTO record_aliases (record_code, alias) VALUES ('SENOR_ROSCAS', 'Caliente');
UPDATE record_definitions SET source = 'DERIVED',
    description = 'Máximo de segundos lugares en torneos secundarios (tournament_placements, place 2)'
    WHERE code = 'CRUZ_AZUL';
UPDATE record_definitions SET source = 'DERIVED',
    description = 'Máximo de torneos secundarios ganados (tournament_placements, place 1)'
    WHERE code = 'TOURNAMENT_CHAMPION';
UPDATE record_definitions SET description = 'Goles 4x4: más goles en un partido 4v4 (suma de ambos equipos)'
    WHERE code = 'TODO_TERRENO';

-- the current holder(s) of each derived record (ties give several rows); lowest_wins records rank the smallest value first
CREATE OR REPLACE VIEW v_record_current AS
WITH ranked AS (
    SELECT c.*, RANK() OVER (PARTITION BY c.record_code
                             ORDER BY CASE WHEN d.lowest_wins THEN -c.value ELSE c.value END DESC) AS rk
    FROM v_record_candidates c JOIN record_definitions d ON d.code = c.record_code WHERE c.value > 0
)
SELECT record_code, player_id, match_id, value, MIN(achieved_on) AS achieved_on
FROM ranked WHERE rk = 1
GROUP BY record_code, player_id, match_id, value;
