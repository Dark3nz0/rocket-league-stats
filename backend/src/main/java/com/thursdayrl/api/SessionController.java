package com.thursdayrl.api;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

/** A session is one Thursday night (BR-SESSION-1): its summary, per-player and per-team numbers and its highlights. */
@RestController
@RequestMapping("/api/v1/sessions")
public class SessionController {

    public record SessionDto(LocalDate date, int matches, int teams, int players, int roscas, int finals) {}
    public record PlayerNightDto(long playerId, String name, boolean bot, int matches, int wins, int losses, int draws,
                                 int points, int goals, int assists, int saves, int shots, int ownGoals, int mvps, int roscas) {}
    public record TeamNightDto(long teamId, String name, int matches, int wins, int losses, int draws,
                               int goalsFor, int goalsAgainst, int roscas) {}
    public record ChampionDto(long teamId, String name, int titles) {}
    public record PartnerDto(long playerId, String name, int sharedWins) {}
    public record HighlightDto(long playerId, String name, int wins, int losses, int mvps, List<PartnerDto> partners) {}
    public record SessionDetailDto(SessionDto summary, ChampionDto champion, HighlightDto best, HighlightDto worst,
                                   List<PlayerNightDto> players, List<TeamNightDto> teams) {}

    private final NamedParameterJdbcTemplate jdbc;

    public SessionController(NamedParameterJdbcTemplate jdbc) { this.jdbc = jdbc; }

    /** Nights, newest first; from and to are optional. */
    @GetMapping
    public List<SessionDto> list(@RequestParam(required = false) LocalDate from, @RequestParam(required = false) LocalDate to) {
        if (from != null && to != null && from.isAfter(to)) throw new IllegalArgumentException("from must not be after to");
        var p = new org.springframework.jdbc.core.namedparam.MapSqlParameterSource().addValue("f", from).addValue("t", to);
        return jdbc.query("""
            SELECT played_on, matches, teams, players, roscas, finals FROM v_session_summary
            WHERE (CAST(:f AS DATE) IS NULL OR played_on >= CAST(:f AS DATE))
              AND (CAST(:t AS DATE) IS NULL OR played_on <= CAST(:t AS DATE))
            ORDER BY played_on DESC""", p, (rs, i) -> summary(rs));
    }

    /**
     * Recap of one night. bots = EXCLUDE (default) | INCLUDE | ONLY filters the player list. best = most wins (needs an MVP),
     * worst = most losses; both are humans only and come with the teammates they won most with.
     */
    @GetMapping("/{date}")
    public SessionDetailDto detail(@PathVariable LocalDate date, @RequestParam(defaultValue = "EXCLUDE") String bots) {
        if (!List.of("EXCLUDE", "INCLUDE", "ONLY").contains(bots)) throw new IllegalArgumentException("bots must be EXCLUDE, INCLUDE or ONLY");
        var found = jdbc.query("SELECT played_on, matches, teams, players, roscas, finals FROM v_session_summary WHERE played_on = :d",
                Map.of("d", date), (rs, i) -> summary(rs));
        if (found.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "no matches on " + date);
        List<PlayerNightDto> all = jdbc.query("""
            SELECT s.player_id, p.name, s.is_bot, s.matches, s.wins, s.losses, s.draws, s.points, s.goals, s.assists, s.saves,
                   s.shots, s.own_goals, s.mvps, s.roscas
            FROM v_session_player_summary s JOIN players p ON p.id = s.player_id WHERE s.played_on = :d
            ORDER BY s.wins DESC, s.mvps DESC, p.name""",
                Map.of("d", date), (rs, i) -> new PlayerNightDto(rs.getLong(1), rs.getString(2), rs.getBoolean(3), rs.getInt(4),
                        rs.getInt(5), rs.getInt(6), rs.getInt(7), rs.getInt(8), rs.getInt(9), rs.getInt(10), rs.getInt(11),
                        rs.getInt(12), rs.getInt(13), rs.getInt(14), rs.getInt(15)));
        var humans = all.stream().filter(p -> !p.bot()).toList();
        var best = humans.stream().filter(p -> p.mvps() > 0)
                .max(java.util.Comparator.comparingInt(PlayerNightDto::wins).thenComparingInt(PlayerNightDto::mvps)
                        .thenComparing(PlayerNightDto::playerId, java.util.Comparator.reverseOrder())).orElse(null);
        var worst = humans.stream().filter(p -> p.losses() > 0)
                .max(java.util.Comparator.comparingInt(PlayerNightDto::losses)
                        .thenComparing(java.util.Comparator.comparingInt(PlayerNightDto::wins).reversed())
                        .thenComparing(PlayerNightDto::playerId, java.util.Comparator.reverseOrder())).orElse(null);
        List<PlayerNightDto> shown = all.stream().filter(p -> switch (bots) {
            case "INCLUDE" -> true; case "ONLY" -> p.bot(); default -> !p.bot(); }).toList();
        List<TeamNightDto> teams = jdbc.query("""
            SELECT s.team_id, c.name, s.matches, s.wins, s.losses, s.draws, s.goals_for, s.goals_against, s.roscas
            FROM v_session_team_summary s LEFT JOIN v_team_current c ON c.team_id = s.team_id WHERE s.played_on = :d
            ORDER BY s.wins DESC, s.goals_for DESC""", Map.of("d", date),
                (rs, i) -> new TeamNightDto(rs.getLong(1), rs.getString(2), rs.getInt(3), rs.getInt(4), rs.getInt(5), rs.getInt(6),
                        rs.getInt(7), rs.getInt(8), rs.getInt(9)));
        var champ = jdbc.query("""
            SELECT c.team_id, t.name, (SELECT COUNT(*) FROM championships x WHERE x.team_id = c.team_id) AS titles
            FROM championships c LEFT JOIN v_team_current t ON t.team_id = c.team_id WHERE c.won_on = :d""",
                Map.of("d", date), (rs, i) -> new ChampionDto(rs.getLong(1), rs.getString(2), rs.getInt(3))).stream().findFirst().orElse(null);
        return new SessionDetailDto(found.get(0), champ, highlight(best, date), highlight(worst, date), shown, teams);
    }

    public record AwardPlayerDto(long playerId, String name, int wins, int losses, int mvps, int goals,
                                 @com.fasterxml.jackson.annotation.JsonIgnore int assists, @com.fasterxml.jackson.annotation.JsonIgnore int saves,
                                 @com.fasterxml.jackson.annotation.JsonIgnore int shots) {}
    public record AwardDto(long playerId, String name, int together) {}
    public record AwardsDto(LocalDate date, int matches, AwardPlayerDto bestPlayer, List<AwardDto> bestPartners,
                            AwardPlayerDto worstPlayer, List<AwardDto> worstPartners) {}

    /**
     * The night's awards (BR-SESSION-4), from every match of the night, humans only. Best player = most wins, then most MVPs; worst =
     * the opposite (fewest wins, then fewest MVPs) among players with at least one loss. Best player's partners = teammates they won most matches with (rank 1 is "best
     * partner", rank 2 "third player who shone"); worst player's partners = teammates they lost most matches with. Ties break by goals, assists, saves, shots
     * (most for the best, fewest for the worst), then name; partners with equal counts are ordered by name. exclude = comma separated names left out (regular-player filter).
     */
    @GetMapping("/{date}/awards")
    public AwardsDto awards(@PathVariable LocalDate date, @RequestParam(defaultValue = "") String exclude) {
        var found = jdbc.query("SELECT played_on, matches, teams, players, roscas, finals FROM v_session_summary WHERE played_on = :d",
                Map.of("d", date), (rs, i) -> summary(rs));
        if (found.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "no matches on " + date);
        List<String> skip = java.util.Arrays.stream(exclude.split(",")).map(x -> x.trim().toLowerCase()).filter(x -> !x.isEmpty()).toList();
        List<AwardPlayerDto> humans = jdbc.query("""
            SELECT s.player_id, p.name, s.wins, s.losses, s.mvps, s.goals, s.assists, s.saves, s.shots FROM v_session_player_summary s JOIN players p ON p.id = s.player_id
            WHERE s.played_on = :d AND NOT s.is_bot""", Map.of("d", date),
                (rs, i) -> new AwardPlayerDto(rs.getLong(1), rs.getString(2), rs.getInt(3), rs.getInt(4), rs.getInt(5), rs.getInt(6), rs.getInt(7), rs.getInt(8), rs.getInt(9))).stream()
                .filter(p -> !skip.contains(p.name().toLowerCase())).toList();
        java.util.Comparator<AwardPlayerDto> byName = java.util.Comparator.comparing(AwardPlayerDto::name);
        var best = humans.stream().min(java.util.Comparator.comparingInt(AwardPlayerDto::wins).reversed()
                .thenComparing(java.util.Comparator.comparingInt(AwardPlayerDto::mvps).reversed())
                .thenComparing(java.util.Comparator.comparingInt(AwardPlayerDto::goals).reversed())
                .thenComparing(java.util.Comparator.comparingInt(AwardPlayerDto::assists).reversed())
                .thenComparing(java.util.Comparator.comparingInt(AwardPlayerDto::saves).reversed())
                .thenComparing(java.util.Comparator.comparingInt(AwardPlayerDto::shots).reversed()).thenComparing(byName)).orElse(null);
        var worst = humans.stream().filter(p -> p.losses() > 0).min(java.util.Comparator.comparingInt(AwardPlayerDto::wins)
                .thenComparingInt(AwardPlayerDto::mvps)
                .thenComparingInt(AwardPlayerDto::goals).thenComparingInt(AwardPlayerDto::assists)
                .thenComparingInt(AwardPlayerDto::saves).thenComparingInt(AwardPlayerDto::shots).thenComparing(byName)).orElse(null);
        return new AwardsDto(date, found.get(0).matches(), best, best == null ? List.of() : teammates(date, best.playerId(), "WIN", skip),
                worst, worst == null ? List.of() : teammates(date, worst.playerId(), "LOSS", skip));
    }

    /** Teammates of one player on one night ranked by how many matches with that result they shared (top 3, humans only). */
    private List<AwardDto> teammates(LocalDate date, long player, String result, List<String> skip) {
        return jdbc.query("""
            SELECT b.player_id, pl.name, COUNT(*) AS n
            FROM v_player_match_results a
            JOIN v_player_match_results b ON b.match_id = a.match_id AND b.side = a.side AND b.player_id <> a.player_id
            JOIN players pl ON pl.id = b.player_id
            WHERE a.played_on = :d AND a.player_id = :p AND a.result = :r AND NOT pl.is_bot
            GROUP BY b.player_id, pl.name ORDER BY n DESC, pl.name""", Map.of("d", date, "p", player, "r", result),
                (rs, i) -> new AwardDto(rs.getLong(1), rs.getString(2), rs.getInt(3))).stream()
                .filter(a -> !skip.contains(a.name().toLowerCase())).limit(3).toList();
    }

    private HighlightDto highlight(PlayerNightDto p, LocalDate date) {
        if (p == null) return null;
        List<PartnerDto> partners = jdbc.query("""
            SELECT w.teammate_id, pl.name, w.shared_wins FROM v_player_shared_wins w JOIN players pl ON pl.id = w.teammate_id
            WHERE w.played_on = :d AND w.player_id = :p AND NOT pl.is_bot
            ORDER BY w.shared_wins DESC, w.teammate_id LIMIT 2""", Map.of("d", date, "p", p.playerId()),
                (rs, i) -> new PartnerDto(rs.getLong(1), rs.getString(2), rs.getInt(3)));
        return new HighlightDto(p.playerId(), p.name(), p.wins(), p.losses(), p.mvps(), partners);
    }

    private static SessionDto summary(java.sql.ResultSet rs) throws java.sql.SQLException {
        return new SessionDto(rs.getObject(1, LocalDate.class), rs.getInt(2), rs.getInt(3), rs.getInt(4), rs.getInt(5), rs.getInt(6));
    }
}
