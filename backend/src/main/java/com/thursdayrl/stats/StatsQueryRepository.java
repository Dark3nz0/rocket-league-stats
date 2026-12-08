package com.thursdayrl.stats;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Repository;

/** All leaderboard numbers are computed on demand from v_player_match_results (no summary tables). */
@Repository
public class StatsQueryRepository {

    private static final String SQL = """
        WITH filtered AS (
            SELECT v.*,
                   -- gaps-and-islands: consecutive equal results share a group id
                   ROW_NUMBER() OVER (PARTITION BY v.player_id ORDER BY v.played_on, v.match_id)
                 - ROW_NUMBER() OVER (PARTITION BY v.player_id, v.result ORDER BY v.played_on, v.match_id) AS grp
            FROM v_player_match_results v
            LEFT JOIN v_match_results r ON r.id = v.match_id
            LEFT JOIN game_modes gm ON gm.id = r.game_mode_id
            WHERE (:bots = 'INCLUDE' OR (:bots = 'EXCLUDE' AND NOT v.is_bot) OR (:bots = 'ONLY' AND v.is_bot))
              %CONDITIONS%
        ),
        streaks AS (
            SELECT player_id, result, MAX(len) AS best FROM (
                SELECT player_id, result, grp, COUNT(*) AS len FROM filtered
                WHERE result IN ('WIN','LOSS') GROUP BY player_id, result, grp) s
            GROUP BY player_id, result
        ),
        champs AS (
            SELECT cr.player_id, COUNT(*) AS n FROM championship_roster cr
            JOIN championships c ON c.id = cr.championship_id
            WHERE TRUE %CHAMPIONSHIP_CONDITIONS%
            GROUP BY cr.player_id
        )
        SELECT p.id, p.name, p.is_bot,
               COUNT(*) AS matches_played,
               COUNT(*) FILTER (WHERE f.result = 'WIN')  AS wins,
               COUNT(*) FILTER (WHERE f.result = 'LOSS') AS losses,
               COUNT(*) FILTER (WHERE f.result = 'DRAW') AS draws,
               SUM(f.points) AS points, SUM(f.goals) AS goals, SUM(f.assists) AS assists, SUM(f.saves) AS saves,
               SUM(f.shots) AS shots, SUM(f.own_goals) AS own_goals,
               COUNT(*) FILTER (WHERE f.mvp)   AS mvp,
               COUNT(*) FILTER (WHERE f.rosca) AS roscas,
               COUNT(*) FILTER (WHERE f.super_rosca)  AS super_roscas,
               COUNT(*) FILTER (WHERE f.mazapan)      AS mazapans,
               COUNT(*) FILTER (WHERE f.comeback_win) AS comeback_wins,
               COALESCE(MAX(cs.longest_championship_win_streak), 0)  AS champ_win_streak,
               COALESCE(MAX(cs.longest_championship_loss_streak), 0) AS champ_loss_streak,
               COALESCE(MAX(c.n), 0) AS championships,
               COALESCE(MAX(sw.best), 0) AS win_streak,
               COALESCE(MAX(sl.best), 0) AS loss_streak
        FROM filtered f
        JOIN players p ON p.id = f.player_id
        LEFT JOIN champs  c  ON c.player_id = p.id
        LEFT JOIN v_player_championship_streaks cs ON cs.player_id = p.id
        LEFT JOIN streaks sw ON sw.player_id = p.id AND sw.result = 'WIN'
        LEFT JOIN streaks sl ON sl.player_id = p.id AND sl.result = 'LOSS'
        GROUP BY p.id, p.name, p.is_bot
        ORDER BY COUNT(*) FILTER (WHERE f.result = 'WIN') DESC, p.name
        """;

    private final NamedParameterJdbcTemplate jdbc;

    public StatsQueryRepository(NamedParameterJdbcTemplate jdbc) { this.jdbc = jdbc; }

    /** bots: EXCLUDE (default), INCLUDE or ONLY. Bots are individuals; they never count for a team. */
    public List<PlayerLeaderboardDto> playerLeaderboard(StatsFilter filter, String bots) {
        var params = filter.params().addValue("bots", botsMode(bots));
        String sql = SQL.replace("%CONDITIONS%", StatsFilter.CONDITIONS)
                .replace("%CHAMPIONSHIP_CONDITIONS%", StatsFilter.CHAMPIONSHIP_CONDITIONS);
        return jdbc.query(sql, params, (rs, i) -> {
            long played = rs.getLong("matches_played"), wins = rs.getLong("wins"), mvp = rs.getLong("mvp"),
                 roscas = rs.getLong("roscas"), goals = rs.getLong("goals"), points = rs.getLong("points"),
                 assists = rs.getLong("assists"), saves = rs.getLong("saves"), shots = rs.getLong("shots");
            double n = Math.max(played, 1);
            return new PlayerLeaderboardDto(rs.getLong("id"), rs.getString("name"), rs.getBoolean("is_bot"),
                    played, wins, rs.getLong("losses"), rs.getLong("draws"), wins / n,
                    points, goals, assists, saves, shots, rs.getLong("own_goals"),
                    points / n, goals / n, assists / n, saves / n, shots / n, shots == 0 ? 0 : (double) goals / shots,
                    mvp, roscas, rs.getLong("super_roscas"), rs.getLong("mazapans"), rs.getLong("comeback_wins"),
                    mvp / n, roscas / n,
                    rs.getLong("championships"), rs.getLong("win_streak"), rs.getLong("loss_streak"),
                    rs.getLong("champ_win_streak"), rs.getLong("champ_loss_streak"));
        });
    }

    private static final java.util.Set<String> PERIODS = java.util.Set.of("WEEK", "QUARTER", "YEAR");

    /** Every row carries the change (*_delta) versus the previous period the player was active in. */
    public List<Map<String, Object>> playerPeriods(String type, String bots) {
        return jdbc.queryForList("""
            SELECT p.name, d.* FROM v_player_period_diff d JOIN players p ON p.id = d.player_id
            WHERE d.period_type = :type
              AND (:bots = 'INCLUDE' OR (:bots = 'EXCLUDE' AND NOT d.is_bot) OR (:bots = 'ONLY' AND d.is_bot))
            ORDER BY d.period_start DESC, p.name""", Map.of("type", period(type), "bots", botsMode(bots)));
    }

    /** No filter: the plain view. With filters: the same columns computed from the matches that pass them. */
    public List<Map<String, Object>> teamTotals(StatsFilter filter) {
        if (filter.isEmpty()) return jdbc.queryForList("SELECT * FROM v_team_totals ORDER BY wins DESC, name", Map.of());
        String sql = ("""
            SELECT v.team_id, @LABEL@ AS name,
                   EXISTS (SELECT 1 FROM team_names n WHERE n.team_id = v.team_id) AS has_name,
                   COUNT(*) AS matches_played,
                   COUNT(*) FILTER (WHERE v.result = 'WIN')  AS wins,
                   COUNT(*) FILTER (WHERE v.result = 'LOSS') AS losses,
                   COUNT(*) FILTER (WHERE v.result = 'DRAW') AS draws,
                   SUM(v.goals_for) AS goals_for, SUM(v.goals_against) AS goals_against,
                   SUM(v.points) AS points, SUM(v.assists) AS assists, SUM(v.saves) AS saves, SUM(v.shots) AS shots,
                   SUM(v.own_goals) AS own_goals,
                   COUNT(*) FILTER (WHERE v.rosca) AS roscas, COUNT(*) FILTER (WHERE v.super_rosca) AS super_roscas,
                   COUNT(*) FILTER (WHERE v.mazapan) AS mazapans, COUNT(*) FILTER (WHERE v.comeback_win) AS comeback_wins,
                   (SELECT COUNT(*) FROM championships c WHERE c.team_id = v.team_id %CHAMPIONSHIP_CONDITIONS%) AS championships
            FROM v_team_match_results v
            LEFT JOIN v_match_results r ON r.id = v.match_id
            LEFT JOIN game_modes gm ON gm.id = r.game_mode_id
            WHERE TRUE %CONDITIONS%
            GROUP BY v.team_id
            ORDER BY wins DESC, name""")
                .replace("%CONDITIONS%", StatsFilter.CONDITIONS)
                .replace("%CHAMPIONSHIP_CONDITIONS%", StatsFilter.CHAMPIONSHIP_CONDITIONS)
                .replace("@LABEL@", com.thursdayrl.teams.TeamLabelSql.of("v.team_id", "CURRENT_DATE"));
        return jdbc.queryForList(sql, filter.params());
    }

    public List<Map<String, Object>> teamPeriods(String type) {
        return jdbc.queryForList("""
            SELECT %s AS name, d.* FROM v_team_period_diff d
            WHERE d.period_type = :type ORDER BY d.period_start DESC, name""".formatted(com.thursdayrl.teams.TeamLabelSql.of("d.team_id", "d.period_start")), Map.of("type", period(type)));
    }

    private static String botsMode(String bots) {
        String b = bots == null || bots.isBlank() ? "EXCLUDE" : bots.toUpperCase();
        if (!java.util.Set.of("EXCLUDE", "INCLUDE", "ONLY").contains(b)) {
            throw new IllegalArgumentException("bots must be EXCLUDE, INCLUDE or ONLY");
        }
        return b;
    }

    private static String period(String type) {
        String t = type == null ? "" : type.toUpperCase();
        if (!PERIODS.contains(t)) throw new IllegalArgumentException("type must be WEEK, QUARTER or YEAR");
        return t;
    }

    private static final String FINALS_FILTER = """
        WHERE v.is_final
          AND (CAST(:from AS date) IS NULL OR v.played_on >= CAST(:from AS date))
          AND (CAST(:to   AS date) IS NULL OR v.played_on <= CAST(:to   AS date))""";

    /** Finals only: how many each team reached, won, lost... Date filters optional. */
    public List<Map<String, Object>> finalsByTeam(LocalDate from, LocalDate to) {
        return jdbc.queryForList(("""
            SELECT v.team_id, @LABEL@ AS name,
                   COUNT(*) AS finals_played,
                   COUNT(*) FILTER (WHERE v.result = 'WIN')  AS finals_won,
                   COUNT(*) FILTER (WHERE v.result = 'LOSS') AS finals_lost,
                   ROUND(COUNT(*) FILTER (WHERE v.result = 'WIN') * 1.0 / COUNT(*), 3) AS final_win_rate,
                   SUM(v.goals_for) AS goals_for, SUM(v.goals_against) AS goals_against,
                   SUM(v.points) AS points, SUM(v.assists) AS assists, SUM(v.saves) AS saves, SUM(v.shots) AS shots,
                   COUNT(*) FILTER (WHERE v.mazapan) AS mazapans,
                   COUNT(*) FILTER (WHERE v.comeback_win) AS comeback_wins,
                   MIN(v.played_on) AS first_final_on, MAX(v.played_on) AS last_final_on
            FROM v_team_match_results v """ + "\n" + FINALS_FILTER + "\n" + """
            GROUP BY v.team_id ORDER BY finals_won DESC, finals_played DESC, name""").replace("@LABEL@", com.thursdayrl.teams.TeamLabelSql.of("v.team_id", "CURRENT_DATE")), range(from, to));
    }

    public List<Map<String, Object>> finalsByPlayer(LocalDate from, LocalDate to, String bots) {
        return jdbc.queryForList("""
            SELECT p.id AS player_id, p.name, p.is_bot,
                   COUNT(*) AS finals_played,
                   COUNT(*) FILTER (WHERE v.result = 'WIN')  AS finals_won,
                   COUNT(*) FILTER (WHERE v.result = 'LOSS') AS finals_lost,
                   ROUND(COUNT(*) FILTER (WHERE v.result = 'WIN') * 1.0 / COUNT(*), 3) AS final_win_rate,
                   SUM(v.points) AS points, SUM(v.goals) AS goals, SUM(v.assists) AS assists, SUM(v.saves) AS saves,
                   SUM(v.shots) AS shots,
                   COUNT(*) FILTER (WHERE v.mvp) AS mvp,
                   COUNT(*) FILTER (WHERE v.mazapan) AS mazapans
            FROM v_player_match_results v JOIN players p ON p.id = v.player_id """ + "\n" + FINALS_FILTER + "\n" + """
            AND (:bots = 'INCLUDE' OR (:bots = 'EXCLUDE' AND NOT p.is_bot) OR (:bots = 'ONLY' AND p.is_bot))
            GROUP BY p.id, p.name, p.is_bot ORDER BY finals_won DESC, finals_played DESC, p.name""",
                range(from, to).addValue("bots", botsMode(bots)));
    }

    private static MapSqlParameterSource range(LocalDate from, LocalDate to) {
        return new MapSqlParameterSource().addValue("from", from).addValue("to", to);
    }
}
