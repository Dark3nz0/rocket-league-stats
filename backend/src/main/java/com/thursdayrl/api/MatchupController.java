package com.thursdayrl.api;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/**
 * Team profile and matchup, built from v_team_match_results (one row per team per match). Every endpoint takes the same
 * optional bounds: date (one session), from/to, finalsOnly. Nothing is stored; the numbers are computed per request.
 */
@RestController
@RequestMapping("/api/v1/stats")
public class MatchupController {

    /** One team in one match. */
    record Row(long matchId, LocalDate playedOn, String side, boolean isFinal, int goalsFor, int goalsAgainst, String result,
               boolean rosca, boolean superRosca, boolean mazapan, boolean comebackWin) {}

    public record Colors(int blue, int blueWins, int orange, int orangeWins) {}
    public record Streak(String type, int length) {}
    public record TeamSummary(long teamId, String name, int matches, int wins, int draws, int losses, int goalsFor, int goalsAgainst,
                              int roscasGiven, int roscasSuffered, int superRoscas, int mazapans, int comebackWins, Colors colors,
                              Streak currentStreak, int longestWinStreak, List<String> lastResults, LocalDate firstMatch, LocalDate lastMatch) {}
    public record Score(String score, int times) {}
    public record Chance(Double team1, Double team2, int basedOnMatches) {}
    public record Rate(int matches, int count, Double rate) {}
    public record Matchup(TeamSummary team1, TeamSummary team2, int meetings, int team1Wins, int team2Wins, int draws,
                          Score mostFrequentScore, LocalDate lastMeeting, Chance winChance, Rate rosca, Rate superRosca, Rate mazapan,
                          Map<String, Object> bounds) {}

    private final NamedParameterJdbcTemplate jdbc;

    public MatchupController(NamedParameterJdbcTemplate jdbc) { this.jdbc = jdbc; }

    /** All stats of one team against everybody, optionally only finals (finalsOnly=true) or one session (date). */
    @GetMapping("/teams/{id}/profile")
    public TeamSummary profile(@PathVariable long id, @RequestParam(required = false) LocalDate date,
                               @RequestParam(required = false) LocalDate from, @RequestParam(required = false) LocalDate to,
                               @RequestParam(defaultValue = "false") boolean finalsOnly) {
        requireTeam(id);
        checkRange(from, to);
        return summarize(id, rows(id, null, date, from, to, finalsOnly));
    }

    /**
     * Two teams against each other: record, goals, win chance, rosca / super rosca / mazapan frequency, colors, streaks and form,
     * counting only the matches they played against each other. date = one session, finalsOnly = only finals between them.
     */
    @GetMapping("/matchup")
    public Matchup matchup(@RequestParam long team1, @RequestParam long team2, @RequestParam(required = false) LocalDate date,
                           @RequestParam(required = false) LocalDate from, @RequestParam(required = false) LocalDate to,
                           @RequestParam(defaultValue = "false") boolean finalsOnly) {
        if (team1 == team2) throw new IllegalArgumentException("team1 and team2 must differ");
        requireTeam(team1); requireTeam(team2);
        checkRange(from, to);
        List<Row> a = rows(team1, team2, date, from, to, finalsOnly);
        List<Row> b = rows(team2, team1, date, from, to, finalsOnly);
        TeamSummary s1 = summarize(team1, a), s2 = summarize(team2, b);
        int n = a.size();
        int w1 = s1.wins(), w2 = s2.wins(), d = s1.draws();
        // Chance: a side's wins plus half the draws, smoothed with one imaginary win and loss so one old 1-0 is not "100%".
        Chance chance = new Chance(round((w1 + 0.5 * d + 1) / (n + 2)), round((w2 + 0.5 * d + 1) / (n + 2)), n);
        int roscas = s1.roscasSuffered() + s2.roscasSuffered();
        java.util.Set<Long> superMatches = new java.util.HashSet<>();
        a.stream().filter(Row::superRosca).forEach(r -> superMatches.add(r.matchId()));
        b.stream().filter(Row::superRosca).forEach(r -> superMatches.add(r.matchId()));
        int supers = superMatches.size();   // matches where either side showed all zeros, so the rate never passes 100%
        int mz = s1.mazapans() + s2.mazapans();
        Map<String, Integer> scores = new LinkedHashMap<>();
        for (Row r : a) scores.merge(r.goalsFor() + "-" + r.goalsAgainst(), 1, Integer::sum);
        Score top = scores.entrySet().stream().max(Map.Entry.comparingByValue()).map(e -> new Score(e.getKey(), e.getValue())).orElse(null);
        Map<String, Object> bounds = new LinkedHashMap<>();
        bounds.put("date", date); bounds.put("from", from); bounds.put("to", to); bounds.put("finalsOnly", finalsOnly);
        return new Matchup(s1, s2, n, w1, w2, d, top, a.isEmpty() ? null : a.get(a.size() - 1).playedOn(), chance,
                rate(n, roscas), rate(n, supers), rate(n, mz), bounds);
    }

    private static Rate rate(int matches, int count) { return new Rate(matches, count, matches == 0 ? null : round((double) count / matches)); }
    private static Double round(double v) { return Math.round(v * 1000.0) / 1000.0; }

    private static void checkRange(LocalDate from, LocalDate to) {
        if (from != null && to != null && from.isAfter(to)) throw new IllegalArgumentException("from must not be after to");
    }

    private void requireTeam(long id) {
        Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM teams WHERE id = :id", Map.of("id", id), Integer.class);
        if (n == null || n == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "team " + id);
    }

    /** Rows of `team`, optionally only the matches against `opponent`, oldest first. */
    private List<Row> rows(long team, Long opponent, LocalDate date, LocalDate from, LocalDate to, boolean finalsOnly) {
        StringBuilder sql = new StringBuilder("""
            SELECT a.match_id, a.played_on, a.side, a.is_final, a.goals_for, a.goals_against, a.result,
                   a.rosca, a.super_rosca, a.mazapan, a.comeback_win
            FROM v_team_match_results a WHERE a.team_id = :t""");
        var p = new MapSqlParameterSource("t", team);
        if (opponent != null) { sql.append(" AND EXISTS (SELECT 1 FROM v_team_match_results b WHERE b.match_id = a.match_id AND b.team_id = :o)"); p.addValue("o", opponent); }
        if (date != null) { sql.append(" AND a.played_on = :d"); p.addValue("d", date); }
        if (from != null) { sql.append(" AND a.played_on >= :f"); p.addValue("f", from); }
        if (to != null) { sql.append(" AND a.played_on <= :u"); p.addValue("u", to); }
        if (finalsOnly) sql.append(" AND a.is_final");
        sql.append(" ORDER BY a.played_on, a.match_id");
        return jdbc.query(sql.toString(), p, (rs, i) -> row(rs));
    }

    private static Row row(ResultSet rs) throws SQLException {
        return new Row(rs.getLong("match_id"), rs.getObject("played_on", LocalDate.class), rs.getString("side"), rs.getBoolean("is_final"),
                rs.getInt("goals_for"), rs.getInt("goals_against"), rs.getString("result"), rs.getBoolean("rosca"),
                rs.getBoolean("super_rosca"), rs.getBoolean("mazapan"), rs.getBoolean("comeback_win"));
    }

    private TeamSummary summarize(long teamId, List<Row> rows) {
        List<String> names = jdbc.queryForList("SELECT name FROM v_team_current WHERE team_id = :id", Map.of("id", teamId), String.class);
        int w = 0, dr = 0, l = 0, gf = 0, ga = 0, given = 0, suffered = 0, sup = 0, mz = 0, cb = 0, bl = 0, blw = 0, or = 0, orw = 0;
        int longest = 0, run = 0;
        for (Row r : rows) {
            gf += r.goalsFor(); ga += r.goalsAgainst();
            switch (r.result()) { case "WIN" -> { w++; run++; longest = Math.max(longest, run); } case "LOSS" -> { l++; run = 0; } default -> { dr++; run = 0; } }
            if (r.rosca()) suffered++;
            if (r.goalsAgainst() == 0 && r.goalsFor() > 0) given++;
            if (r.superRosca()) sup++;
            if (r.mazapan()) mz++;
            if (r.comebackWin()) cb++;
            if (r.side().equals("BLUE")) { bl++; if (r.result().equals("WIN")) blw++; } else { or++; if (r.result().equals("WIN")) orw++; }
        }
        Streak cur = null;
        if (!rows.isEmpty()) {
            String t = rows.get(rows.size() - 1).result(); int len = 0;
            for (int i = rows.size() - 1; i >= 0 && rows.get(i).result().equals(t); i--) len++;
            cur = new Streak(t, len);
        }
        List<String> last = new ArrayList<>(rows.stream().skip(Math.max(0, rows.size() - 5)).map(Row::result).collect(Collectors.toList()));
        java.util.Collections.reverse(last);
        return new TeamSummary(teamId, names.isEmpty() ? null : names.get(0), rows.size(), w, dr, l, gf, ga, given, suffered, sup, mz, cb,
                new Colors(bl, blw, or, orw), cur, longest, last,
                rows.isEmpty() ? null : rows.get(0).playedOn(), rows.isEmpty() ? null : rows.get(rows.size() - 1).playedOn());
    }
}
