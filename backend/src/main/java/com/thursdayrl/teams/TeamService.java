package com.thursdayrl.teams;

import com.thursdayrl.assets.AssetService;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Team names and logos over time. Plain SQL so statements run in the order the constraints need. */
@Service
public class TeamService {

    public record TeamDto(Long id, String name, boolean hasName, String logoUrl, String sceneUrl) {}
    public record NameDto(Long id, String name, LocalDate validFrom, LocalDate validTo, boolean datesEstimated) {}
    public record LogoDto(Long id, String kind, Long assetId, String url, String description,
                          LocalDate validFrom, LocalDate validTo, boolean datesEstimated) {}
    public record LogoGapDto(Long teamId, String name, String missingKind) {}

    private final NamedParameterJdbcTemplate jdbc;
    private final AssetService assets;
    private final com.thursdayrl.audit.AuditLog audit;
    private static final java.util.List<String> ID = java.util.List.of("id");

    public TeamService(NamedParameterJdbcTemplate jdbc, AssetService assets, com.thursdayrl.audit.AuditLog audit) {
        this.jdbc = jdbc; this.assets = assets; this.audit = audit;
    }

    public List<TeamDto> list() {
        return jdbc.query("SELECT team_id, name, has_name, logo_asset_id, scene_asset_id FROM v_team_current ORDER BY has_name DESC, name",
                (rs, i) -> new TeamDto(rs.getLong("team_id"), rs.getString("name"), rs.getBoolean("has_name"),
                        assets.urlFor(nullableLong(rs.getObject("logo_asset_id"))),
                        assets.urlFor(nullableLong(rs.getObject("scene_asset_id")))));
    }

    public List<NameDto> names(long teamId) {
        requireTeamOr404(teamId);
        return jdbc.query("SELECT id, name, valid_from, valid_to, dates_estimated FROM team_names WHERE team_id = :t ORDER BY valid_from NULLS FIRST",
                Map.of("t", teamId),
                (rs, i) -> new NameDto(rs.getLong("id"), rs.getString("name"),
                        rs.getObject("valid_from", LocalDate.class), rs.getObject("valid_to", LocalDate.class),
                        rs.getBoolean("dates_estimated")));
    }

    /** Replaces the validity dates of one name (a real date clears the estimate flag). */
    @Transactional
    public void setNameDates(long teamId, long nameId, LocalDate from, LocalDate to, boolean estimated) {
        int n = audit.track("team_names", ID, "id = :id", Map.of("id", nameId), () -> jdbc.update("UPDATE team_names SET valid_from = :f, valid_to = :t, dates_estimated = :e WHERE id = :id AND team_id = :team",
                new MapSqlParameterSource("f", from).addValue("t", to).addValue("e", estimated).addValue("id", nameId).addValue("team", teamId)));
        if (n == 0) throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.NOT_FOUND, "name " + nameId + " of team " + teamId);
    }

    /** Ends the current name on {@code effectiveFrom} and starts the new one that day. */
    @Transactional
    public void rename(long teamId, String newName, LocalDate effectiveFrom) {
        requireTeam(teamId);
        var p = new MapSqlParameterSource().addValue("t", teamId).addValue("n", newName.trim()).addValue("d", effectiveFrom);
        audit.track("team_names", ID, "team_id = :t", Map.of("t", teamId), () -> {
            jdbc.update("""
                UPDATE team_names SET valid_to = :d
                WHERE team_id = :t AND valid_to IS NULL AND (valid_from IS NULL OR valid_from < :d)""", p);
            jdbc.update("INSERT INTO team_names (team_id, name, valid_from) VALUES (:t, :n, :d)", p);
        });
    }

    public List<LogoDto> logos(long teamId) {
        requireTeamOr404(teamId);
        return jdbc.query("""
            SELECT id, kind_code, asset_id, description, valid_from, valid_to, dates_estimated FROM team_logos
            WHERE team_id = :t ORDER BY kind_code, valid_from NULLS FIRST""", Map.of("t", teamId),
                (rs, i) -> new LogoDto(rs.getLong("id"), rs.getString("kind_code"), rs.getLong("asset_id"),
                        assets.urlFor(rs.getLong("asset_id")), rs.getString("description"),
                        rs.getObject("valid_from", LocalDate.class), rs.getObject("valid_to", LocalDate.class),
                        rs.getBoolean("dates_estimated")));
    }

    /** Replaces the validity dates of one logo (a real date clears the estimate flag). */
    @Transactional
    public void setLogoDates(long teamId, long logoId, LocalDate from, LocalDate to, boolean estimated) {
        int n = audit.track("team_logos", ID, "id = :id", Map.of("id", logoId), () -> jdbc.update("UPDATE team_logos SET valid_from = :f, valid_to = :t, dates_estimated = :e WHERE id = :id AND team_id = :team",
                new MapSqlParameterSource("f", from).addValue("t", to).addValue("e", estimated).addValue("id", logoId).addValue("team", teamId)));
        if (n == 0) throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.NOT_FOUND, "logo " + logoId + " of team " + teamId);
    }

    /** New logo of {@code kind} from {@code validFrom}; the one active before it is closed that day. */
    @Transactional
    public void addLogo(long teamId, String kind, Long assetId, String imageUrl, String description, LocalDate validFrom) {
        requireTeam(teamId);
        long asset = assetId != null ? assets.get(assetId).getId() : assets.registerExternalUrl(imageUrl).getId();
        var p = new MapSqlParameterSource().addValue("t", teamId).addValue("k", kind.toUpperCase())
                .addValue("a", asset).addValue("desc", description).addValue("d", validFrom);
        audit.track("team_logos", ID, "team_id = :t", Map.of("t", teamId), () -> {
            jdbc.update("""
                UPDATE team_logos SET valid_to = :d
                WHERE team_id = :t AND kind_code = :k AND valid_to IS NULL AND (valid_from IS NULL OR valid_from < :d)""", p);
            jdbc.update("INSERT INTO team_logos (team_id, kind_code, asset_id, description, valid_from) VALUES (:t, :k, :a, :desc, :d)", p);
        });
    }

    /** First name of an unnamed team (valid from the beginning, so older matches show it too). No-op if named. */
    @Transactional
    public boolean nameIfMissing(long teamId, String name) {
        Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM team_names WHERE team_id = :t", Map.of("t", teamId), Integer.class);
        if (n != null && n > 0) return false;
        audit.track("team_names", ID, "team_id = :t", Map.of("t", teamId), () ->
                jdbc.update("INSERT INTO team_names (team_id, name) VALUES (:t, :n)", Map.of("t", teamId, "n", name.trim())));
        return true;
    }

    /** Adds the first logo of a kind; no-op when the team already has one of that kind. */
    @Transactional
    public boolean addLogoIfMissing(long teamId, String kind, Long assetId, String imageUrl, LocalDate validFrom) {
        Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM team_logos WHERE team_id = :t AND kind_code = :k",
                Map.of("t", teamId, "k", kind), Integer.class);
        if (n != null && n > 0) return false;
        addLogo(teamId, kind, assetId, imageUrl, null, validFrom);
        return true;
    }

    public List<LogoGapDto> logoGaps() {
        return jdbc.query("SELECT team_id, name, missing_kind FROM v_team_logo_gaps ORDER BY name, missing_kind",
                (rs, i) -> new LogoGapDto(rs.getLong("team_id"), rs.getString("name"), rs.getString("missing_kind")));
    }

    private void requireTeamOr404(long teamId) {
        Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM teams WHERE id = :t", Map.of("t", teamId), Integer.class);
        if (n == null || n == 0) throw new org.springframework.web.server.ResponseStatusException(
                org.springframework.http.HttpStatus.NOT_FOUND, "team " + teamId);
    }

    private void requireTeam(long teamId) {
        Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM teams WHERE id = :t", Map.of("t", teamId), Integer.class);
        if (n == null || n == 0) throw new IllegalArgumentException("team " + teamId + " not found");
    }

    private static Long nullableLong(Object o) { return o == null ? null : ((Number) o).longValue(); }
}
