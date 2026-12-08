package com.thursdayrl.api;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

/** Declared members of a team: for teams known from outside the match data (rosters otherwise derive from matches). */
@RestController
@RequestMapping("/api/v1/teams/{id}/members")
public class TeamMembersController {

    public record MemberDto(Long playerId, String name, String source) {}
    public record SetMembersRequest(@NotNull List<Long> playerIds) {}

    private final NamedParameterJdbcTemplate jdbc;

    private final com.thursdayrl.audit.AuditLog audit;

    public TeamMembersController(NamedParameterJdbcTemplate jdbc, com.thursdayrl.audit.AuditLog audit) { this.jdbc = jdbc; this.audit = audit; }

    @GetMapping
    public List<MemberDto> members(@PathVariable long id) {
        requireTeam(id);
        return jdbc.query("SELECT m.player_id, p.name, m.source FROM team_members m JOIN players p ON p.id = m.player_id "
                        + "WHERE m.team_id = :t ORDER BY p.name", Map.of("t", id),
                (rs, i) -> new MemberDto(rs.getLong(1), rs.getString(2), rs.getString(3)));
    }

    /** Replaces the declared members. Bots cannot be team members. */
    @PutMapping
    @Transactional
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void set(@PathVariable long id, @Valid @RequestBody SetMembersRequest req) {
        requireTeam(id);
        for (Long pid : req.playerIds()) {
            Boolean bot = jdbc.query("SELECT is_bot FROM players WHERE id = :p", Map.of("p", pid),
                    rs -> rs.next() ? rs.getBoolean(1) : null);
            if (bot == null) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "player " + pid);
            if (bot) throw new IllegalArgumentException("bots cannot be team members: " + pid);
        }
        audit.track("team_members", List.of("team_id", "player_id"), "team_id = :t", Map.of("t", id), () -> {
            jdbc.update("DELETE FROM team_members WHERE team_id = :t", Map.of("t", id));
            for (Long pid : req.playerIds()) {
                jdbc.update("INSERT INTO team_members (team_id, player_id, source) VALUES (:t, :p, 'MANUAL')",
                        Map.of("t", id, "p", pid));
            }
        });
    }

    private void requireTeam(long id) {
        Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM teams WHERE id = :t", Map.of("t", id), Integer.class);
        if (n == null || n == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "team " + id);
    }
}
