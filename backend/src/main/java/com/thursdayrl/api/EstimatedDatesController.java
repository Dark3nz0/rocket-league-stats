package com.thursdayrl.api;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** One worklist of every date that is still an estimate, so they can be replaced with real ones. */
@RestController
@RequestMapping("/api/v1/estimated-dates")
public class EstimatedDatesController {

    /** type = TEAM_NAME | TEAM_LOGO | PLAYER_LOGO | TOURNAMENT; for a tournament validFrom is the day it was held. */
    public record EstimatedDateDto(String type, long id, Long ownerId, String label, LocalDate validFrom, LocalDate validTo) {}

    private final NamedParameterJdbcTemplate jdbc;

    public EstimatedDatesController(NamedParameterJdbcTemplate jdbc) { this.jdbc = jdbc; }

    @GetMapping
    public List<EstimatedDateDto> all() {
        return jdbc.query("""
            SELECT 'TEAM_NAME' AS type, n.id, n.team_id AS owner_id, n.name AS label, n.valid_from, n.valid_to
              FROM team_names n WHERE n.dates_estimated
            UNION ALL
            SELECT 'TEAM_LOGO', l.id, l.team_id, COALESCE(c.name, 'team ' || l.team_id) || ' ' || l.kind_code, l.valid_from, l.valid_to
              FROM team_logos l LEFT JOIN v_team_current c ON c.team_id = l.team_id WHERE l.dates_estimated
            UNION ALL
            SELECT 'PLAYER_LOGO', l.id, l.player_id, p.name || ' ' || l.kind_code, l.valid_from, l.valid_to
              FROM player_logos l JOIN players p ON p.id = l.player_id WHERE l.dates_estimated
            UNION ALL
            SELECT 'TOURNAMENT', t.id, t.id, t.name, t.held_on, NULL FROM tournaments t WHERE t.held_on_estimated
            ORDER BY 1, 4""", Map.of(), (rs, i) -> new EstimatedDateDto(rs.getString("type"), rs.getLong("id"),
                rs.getLong("owner_id"), rs.getString("label"), rs.getObject("valid_from", LocalDate.class),
                rs.getObject("valid_to", LocalDate.class)));
    }
}
