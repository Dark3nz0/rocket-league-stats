package com.thursdayrl.api;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/** Find a team from what people type in chat: its name, or the players that form it. */
@RestController
@RequestMapping("/api/v1/teams")
public class TeamLookupController {

    public record Resolved(Long teamId, String name, boolean hasName, boolean known, List<String> players, int timesTogether) {}

    private final NamedParameterJdbcTemplate jdbc;

    public TeamLookupController(NamedParameterJdbcTemplate jdbc) { this.jdbc = jdbc; }

    /**
     * Either name=Los Betozz (any name the team ever had, case-insensitive) or players=Hugo,Pp,Fabri (names or aliases).
     * For players the team is the one that already fielded exactly that set of humans; known=false when none did
     * (a new team would be created when the match is saved). 404 for an unknown name or player.
     */
    @GetMapping("/resolve")
    public Resolved resolve(@RequestParam(required = false) String name, @RequestParam(required = false) String players,
                            @RequestParam(required = false) LocalDate on) {
        if ((name == null || name.isBlank()) == (players == null || players.isBlank()))
            throw new IllegalArgumentException("send exactly one of name or players");
        if (name != null && !name.isBlank()) {
            List<Long> ids = jdbc.queryForList("""
                SELECT team_id FROM team_names WHERE lower(name) = lower(:n)
                ORDER BY (valid_to IS NULL) DESC, valid_from DESC NULLS LAST LIMIT 1""", Map.of("n", name.trim().replaceAll("\\s+", " ")), Long.class);
            if (ids.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "no team named " + name);
            return describe(ids.get(0), true, names(ids.get(0)));
        }
        List<Long> playerIds = new java.util.ArrayList<>();
        List<String> shown = new java.util.ArrayList<>();
        for (String item : players.split(",")) {
            if (item.isBlank()) continue;
            String raw = item.trim();
            List<Map<String, Object>> found = jdbc.queryForList("""
                SELECT p.id, p.name FROM players p WHERE lower(p.name) = lower(:n) AND NOT p.is_bot
                UNION SELECT p.id, p.name FROM player_aliases a JOIN players p ON p.id = a.player_id
                WHERE lower(a.alias) = lower(:n) AND NOT p.is_bot""", Map.of("n", raw.trim()));
            if (found.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "no player " + raw);
            long id = ((Number) found.get(0).get("id")).longValue();
            if (!playerIds.contains(id)) { playerIds.add(id); shown.add((String) found.get(0).get("name")); }
        }
        if (playerIds.isEmpty()) throw new IllegalArgumentException("players needs at least one name");
        String arr = "{" + playerIds.stream().sorted().map(String::valueOf).collect(Collectors.joining(",")) + "}";
        List<Map<String, Object>> teams = jdbc.queryForList("""
            SELECT x.team_id, COUNT(*) AS times FROM (
                SELECT team_id, match_id, array_agg(player_id ORDER BY player_id) AS a FROM v_team_match_roster GROUP BY team_id, match_id) x
            WHERE x.a = CAST(:arr AS bigint[]) GROUP BY x.team_id ORDER BY times DESC, x.team_id LIMIT 1""", new MapSqlParameterSource("arr", arr));
        if (teams.isEmpty()) return new Resolved(null, null, false, false, shown, 0);
        long teamId = ((Number) teams.get(0).get("team_id")).longValue();
        return describe(teamId, true, shown, ((Number) teams.get(0).get("times")).intValue());
    }

    private List<String> names(long teamId) {
        return jdbc.queryForList("SELECT DISTINCT p.name FROM team_members m JOIN players p ON p.id = m.player_id WHERE m.team_id = :t ORDER BY 1",
                Map.of("t", teamId), String.class);
    }

    private Resolved describe(long teamId, boolean known, List<String> players) { return describe(teamId, known, players, 0); }

    private Resolved describe(long teamId, boolean known, List<String> players, int times) {
        var cur = jdbc.queryForList("SELECT name, has_name FROM v_team_current WHERE team_id = :t", Map.of("t", teamId));
        String n = cur.isEmpty() ? null : (String) cur.get(0).get("name");
        boolean has = !cur.isEmpty() && Boolean.TRUE.equals(cur.get(0).get("has_name"));
        return new Resolved(teamId, has ? n : null, has, known, players, times);
    }
}
