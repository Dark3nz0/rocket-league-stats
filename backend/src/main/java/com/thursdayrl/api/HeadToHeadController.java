package com.thursdayrl.api;

import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.web.bind.annotation.*;
import java.time.LocalDate;

/** Rivalries (two teams or two players facing each other) and the current championship streaks. */
@RestController
@RequestMapping("/api/v1/stats")
public class HeadToHeadController {

    public record ScoreDto(String score, int times) {}
    public record HeadToHeadDto(long firstId, long secondId, int matches, int firstWins, int secondWins, int draws,
                                int firstGoals, int secondGoals, int firstRoscas, int secondRoscas, ScoreDto mostFrequentScore) {}
    public record StreakDto(long playerId, String name, int currentWinStreak, int currentLossStreak, LocalDate lastWeek) {}

    private final NamedParameterJdbcTemplate jdbc;

    public HeadToHeadController(NamedParameterJdbcTemplate jdbc) { this.jdbc = jdbc; }

    /** All matches between two teams; date limits it to one night. The score reads first team - second team. */
    @GetMapping("/head-to-head/teams")
    public HeadToHeadDto teams(@RequestParam long team1, @RequestParam long team2, @RequestParam(required = false) LocalDate date) {
        requireBoth("teams", team1, team2);
        return headToHead("v_team_head_to_head", "team_id", team1, team2, date,
                "goals_for", "goals_against", "rosca", "opponent_rosca");
    }

    /** All matches in which two players were on opposite sides. The score is the match score from the first player's side. */
    @GetMapping("/head-to-head/players")
    public HeadToHeadDto players(@RequestParam long player1, @RequestParam long player2, @RequestParam(required = false) LocalDate date) {
        requireBoth("players", player1, player2);
        return headToHead("v_player_head_to_head", "player_id", player1, player2, date,
                "team_goals", "opponent_goals", "rosca", "opponent_rosca");
    }

    private void requireBoth(String table, long a, long b) {
        Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM " + table + " WHERE id IN (:a, :b)",
                Map.of("a", a, "b", b), Integer.class);
        long expected = a == b ? 1 : 2;
        if (n == null || n < expected) throw new org.springframework.web.server.ResponseStatusException(
                org.springframework.http.HttpStatus.NOT_FOUND, "unknown " + table.substring(0, table.length() - 1));
    }

    /** Current weekly-championship streaks per player (humans only unless bots=INCLUDE), longest win streak first. */
    @GetMapping("/players/streaks")
    public List<StreakDto> streaks(@RequestParam(defaultValue = "EXCLUDE") String bots) {
        if (!List.of("EXCLUDE", "INCLUDE", "ONLY").contains(bots.toUpperCase())) throw new IllegalArgumentException("bots must be EXCLUDE, INCLUDE or ONLY");
        bots = bots.toUpperCase();
        return jdbc.query("""
            SELECT s.player_id, p.name, s.current_win_streak, s.current_loss_streak, s.last_championship_week
            FROM v_player_championship_current s JOIN players p ON p.id = s.player_id
            WHERE (:bots = 'INCLUDE' OR (:bots = 'EXCLUDE' AND NOT p.is_bot) OR (:bots = 'ONLY' AND p.is_bot))
            ORDER BY s.current_win_streak DESC, s.current_loss_streak, p.name""", Map.of("bots", bots),
                (rs, i) -> new StreakDto(rs.getLong(1), rs.getString(2), rs.getInt(3), rs.getInt(4), rs.getObject(5, LocalDate.class)));
    }

    private HeadToHeadDto headToHead(String view, String idCol, long first, long second, LocalDate date,
                                     String forCol, String againstCol, String roscaCol, String oppRoscaCol) {
        var p = new MapSqlParameterSource().addValue("a", first).addValue("b", second).addValue("d", date);
        String roscas = "SUM(CASE WHEN " + roscaCol + " THEN 1 ELSE 0 END), SUM(CASE WHEN " + oppRoscaCol + " THEN 1 ELSE 0 END)";
        String where = " WHERE " + idCol + " = :a AND opponent_id = :b AND (CAST(:d AS DATE) IS NULL OR played_on = CAST(:d AS DATE))";
        int[] t = jdbc.queryForObject("SELECT COUNT(*), SUM(CASE WHEN result = 'WIN' THEN 1 ELSE 0 END), SUM(CASE WHEN result = 'LOSS' THEN 1 ELSE 0 END), "
                + "SUM(CASE WHEN result = 'DRAW' THEN 1 ELSE 0 END), COALESCE(SUM(" + forCol + "), 0), COALESCE(SUM(" + againstCol + "), 0), "
                + roscas + " FROM " + view + where, p, (rs, i) -> new int[]{rs.getInt(1), rs.getInt(2), rs.getInt(3), rs.getInt(4),
                        rs.getInt(5), rs.getInt(6), rs.getInt(7), rs.getInt(8)});
        List<ScoreDto> score = jdbc.query("SELECT " + forCol + ", " + againstCol + ", COUNT(*) AS n FROM " + view + where
                + " GROUP BY " + forCol + ", " + againstCol + " ORDER BY n DESC, " + forCol + " DESC, " + againstCol + " DESC",
                p, (rs, i) -> new ScoreDto(rs.getInt(1) + "-" + rs.getInt(2), rs.getInt(3)));
        return new HeadToHeadDto(first, second, t[0], t[1], t[2], t[3], t[4], t[5], t[6], t[7], score.isEmpty() ? null : score.get(0));
    }
}
