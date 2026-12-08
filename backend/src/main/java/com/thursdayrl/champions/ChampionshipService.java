package com.thursdayrl.champions;

import com.thursdayrl.ingestion.IngestMatchCommand.Crowning;
import com.thursdayrl.teams.TeamService;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Crowns the winner of a final: title row + roster, and names / logos the team when it still has none. */
@Service
public class ChampionshipService {

    /** needs* tell the UI what to ask the group for next. */
    public record CrownResult(Long championshipId, Long teamId, String teamLabel,
                              boolean needsName, boolean needsLogo, boolean needsScene) {}

    private final NamedParameterJdbcTemplate jdbc;
    private final TeamService teams;
    private final com.thursdayrl.audit.AuditLog audit;

    public ChampionshipService(NamedParameterJdbcTemplate jdbc, TeamService teams, com.thursdayrl.audit.AuditLog audit) {
        this.jdbc = jdbc; this.teams = teams; this.audit = audit;
    }

    @Transactional
    public CrownResult crown(long matchId, long teamId, LocalDate wonOn, List<Long> playerIds, Crowning crowning) {
        var p = new MapSqlParameterSource().addValue("m", matchId).addValue("t", teamId).addValue("d", wonOn);
        List<Long> existing = jdbc.queryForList("SELECT id FROM championships WHERE match_id = :m", p, Long.class);
        long champId;
        if (existing.isEmpty()) {
            champId = audit.track("championships", java.util.List.of("id"), "match_id = :m", Map.of("m", matchId),
                    () -> jdbc.queryForObject(
                    "INSERT INTO championships (won_on, team_id, match_id) VALUES (:d, :t, :m) RETURNING id", p, Long.class));
            final long cid = champId;
            audit.track("championship_roster", java.util.List.of("championship_id", "player_id"),
                    "championship_id = :c", Map.of("c", cid), () -> {
                for (Long pid : playerIds) {
                    jdbc.update("INSERT INTO championship_roster (championship_id, player_id) VALUES (:c, :p) ON CONFLICT DO NOTHING",
                            Map.of("c", cid, "p", pid));
                }
            });
        } else {
            champId = existing.get(0);
        }

        if (crowning != null) {
            if (crowning.teamName() != null && !crowning.teamName().isBlank()) {
                teams.nameIfMissing(teamId, crowning.teamName());
            }
            if (crowning.logoAssetId() != null || notBlank(crowning.logoUrl())) {
                teams.addLogoIfMissing(teamId, "LOGO", crowning.logoAssetId(), crowning.logoUrl(), wonOn);
            }
            if (crowning.sceneAssetId() != null || notBlank(crowning.sceneUrl())) {
                teams.addLogoIfMissing(teamId, "SCENE", crowning.sceneAssetId(), crowning.sceneUrl(), wonOn);
            }
        }
        return status(champId, teamId, wonOn);
    }

    private CrownResult status(long champId, long teamId, LocalDate on) {
        var p = Map.of("t", teamId, "d", on);
        return jdbc.queryForObject("""
            SELECT %s AS label,
                   NOT EXISTS (SELECT 1 FROM team_names WHERE team_id = :t) AS needs_name,
                   NOT EXISTS (SELECT 1 FROM team_logos WHERE team_id = :t AND kind_code = 'LOGO') AS needs_logo,
                   NOT EXISTS (SELECT 1 FROM team_logos WHERE team_id = :t AND kind_code = 'SCENE') AS needs_scene
            """.formatted(com.thursdayrl.teams.TeamLabelSql.of(":t", ":d")), p, (rs, i) -> new CrownResult(champId, teamId, rs.getString("label"),
                rs.getBoolean("needs_name"), rs.getBoolean("needs_logo"), rs.getBoolean("needs_scene")));
    }

    /** Removes the crowning of a match (the final was edited or deleted). */
    @Transactional
    public void uncrown(long matchId) {
        var ids = jdbc.queryForList("SELECT id FROM championships WHERE match_id = :m", Map.of("m", matchId), Long.class);
        for (Long id : ids) {
            audit.track("championship_roster", java.util.List.of("championship_id", "player_id"),
                    "championship_id = :c", Map.of("c", id),
                    () -> jdbc.update("DELETE FROM championship_roster WHERE championship_id = :c", Map.of("c", id)));
        }
        audit.track("championships", java.util.List.of("id"), "match_id = :m", Map.of("m", matchId),
                () -> jdbc.update("DELETE FROM championships WHERE match_id = :m", Map.of("m", matchId)));
    }

    /** Champions whose team still lacks a name, logo or scene. */
    public List<Map<String, Object>> incomplete() {
        return jdbc.queryForList("SELECT * FROM v_champions_incomplete ORDER BY won_on DESC", Map.of());
    }

    private static boolean notBlank(String s) { return s != null && !s.isBlank(); }
}
