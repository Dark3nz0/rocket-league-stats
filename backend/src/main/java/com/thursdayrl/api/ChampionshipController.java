package com.thursdayrl.api;

import com.thursdayrl.teams.TeamLabelSql;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.web.bind.annotation.*;

/** Who won each night (the winners of the final). Created by recording a final; read-only here. */
@RestController
@RequestMapping("/api/v1/championships")
public class ChampionshipController {

    public record RosterDto(long playerId, String name) {}
    public record ChampionshipDto(long id, LocalDate wonOn, long teamId, String team, long matchId, List<RosterDto> roster) {}

    private final NamedParameterJdbcTemplate jdbc;

    public ChampionshipController(NamedParameterJdbcTemplate jdbc) { this.jdbc = jdbc; }

    /** Newest first. year or from/to optional; limit defaults to 100 (max 500). */
    @GetMapping
    public List<ChampionshipDto> list(@RequestParam(required = false) Integer year,
                                      @RequestParam(required = false) LocalDate from,
                                      @RequestParam(required = false) LocalDate to,
                                      @RequestParam(defaultValue = "100") int limit) {
        if (year != null) { from = LocalDate.of(year, 1, 1); to = LocalDate.of(year, 12, 31); }
        if (from != null && to != null && from.isAfter(to)) throw new IllegalArgumentException("from must not be after to");
        var p = new MapSqlParameterSource().addValue("from", from).addValue("to", to)
                .addValue("n", Math.max(1, Math.min(limit, 500)));
        Map<Long, ChampionshipDto> byId = new LinkedHashMap<>();
        jdbc.query("""
            SELECT c.id, c.won_on, c.team_id, %s AS team, c.match_id
            FROM championships c
            WHERE (CAST(:from AS date) IS NULL OR c.won_on >= CAST(:from AS date))
              AND (CAST(:to   AS date) IS NULL OR c.won_on <= CAST(:to   AS date))
            ORDER BY c.won_on DESC, c.id DESC LIMIT :n""".formatted(TeamLabelSql.of("c.team_id", "c.won_on")), p, rs -> {
            byId.put(rs.getLong("id"), new ChampionshipDto(rs.getLong("id"), rs.getObject("won_on", LocalDate.class),
                    rs.getLong("team_id"), rs.getString("team"), rs.getLong("match_id"), new ArrayList<>()));
        });
        if (!byId.isEmpty()) {
            jdbc.query("""
                SELECT cr.championship_id, pl.id, pl.name FROM championship_roster cr JOIN players pl ON pl.id = cr.player_id
                WHERE cr.championship_id IN (:ids) ORDER BY pl.name""", Map.of("ids", byId.keySet()), rs -> {
                byId.get(rs.getLong(1)).roster().add(new RosterDto(rs.getLong(2), rs.getString(3)));
            });
        }
        return new ArrayList<>(byId.values());
    }
}
