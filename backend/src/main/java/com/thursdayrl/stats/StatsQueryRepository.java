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
            WHERE (CAST(:from AS date) IS NULL OR v.played_on >= CAST(:from AS date))
              AND (CAST(:to   AS date) IS NULL OR v.played_on <= CAST(:to   AS date))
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
            WHERE (CAST(:from AS date) IS NULL OR c.won_on >= CAST(:from AS date))
              AND (CAST(:to   AS date) IS NULL OR c.won_on <= CAST(:to   AS date))
            GROUP BY cr.player_id
        )
        SELECT p.id, p.name,
               COUNT(*) AS matches_played,
               COUNT(*) FILTER (WHERE f.result = 'WIN')  AS wins,
               COUNT(*) FILTER (WHERE f.result = 'LOSS') AS losses,
               SUM(f.goals) AS goals, SUM(f.assists) AS assists, SUM(f.saves) AS saves, SUM(f.own_goals) AS own_goals,
               COUNT(*) FILTER (WHERE f.mvp)   AS mvp,
               COUNT(*) FILTER (WHERE f.rosca) AS roscas,
               COALESCE(MAX(c.n), 0) AS championships,
               COALESCE(MAX(sw.best), 0) AS win_streak,
               COALESCE(MAX(sl.best), 0) AS loss_streak
        FROM filtered f
        JOIN players p ON p.id = f.player_id
        LEFT JOIN champs  c  ON c.player_id = p.id
        LEFT JOIN streaks sw ON sw.player_id = p.id AND sw.result = 'WIN'
        LEFT JOIN streaks sl ON sl.player_id = p.id AND sl.result = 'LOSS'
        GROUP BY p.id, p.name
        ORDER BY COUNT(*) FILTER (WHERE f.result = 'WIN') DESC, p.name
        """;

    private final NamedParameterJdbcTemplate jdbc;

    public StatsQueryRepository(NamedParameterJdbcTemplate jdbc) { this.jdbc = jdbc; }

    public List<PlayerLeaderboardDto> playerLeaderboard(LocalDate from, LocalDate to) {
        var params = new MapSqlParameterSource().addValue("from", from).addValue("to", to);
        return jdbc.query(SQL, params, (rs, i) -> {
            long played = rs.getLong("matches_played"), wins = rs.getLong("wins"), mvp = rs.getLong("mvp"),
                 roscas = rs.getLong("roscas"), goals = rs.getLong("goals");
            double n = Math.max(played, 1);
            return new PlayerLeaderboardDto(rs.getLong("id"), rs.getString("name"), played, wins,
                    rs.getLong("losses"), wins / n, goals, rs.getLong("assists"), rs.getLong("saves"),
                    rs.getLong("own_goals"), mvp, roscas, goals / n, mvp / n, roscas / n,
                    rs.getLong("championships"), rs.getLong("win_streak"), rs.getLong("loss_streak"));
        });
    }
}
