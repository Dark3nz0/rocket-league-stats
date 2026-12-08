package com.thursdayrl.api;

import com.thursdayrl.assets.AssetService;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

/** Side tournaments: tracked for the record only, never with stats. */
@RestController
@RequestMapping("/api/v1/tournaments")
public class TournamentController {

    public record TournamentDto(Long id, String name, List<String> formats, String challongeUrl, String organizer,
                                String rules, String logoUrl, Long logoAssetId,
                                @Schema(description = "SINGLE_ELIMINATION, DOUBLE_ELIMINATION, ROUND_ROBIN, SWISS, FREE_FOR_ALL or OTHER; null when unknown")
                                String bracketType,
                                @Schema(description = "What happened at the tournament") String summary,
                                @Schema(description = "Day the tournament was played; null when unknown") LocalDate heldOn,
                                @Schema(description = "true when heldOn is a placeholder nobody verified; false when someone supplied the real date")
                                boolean heldOnEstimated) {}
    public record TournamentRequest(@NotBlank String name, List<String> formats, String challongeUrl, String organizer,
                                    String rules,
                                    @Schema(description = "External logo address; send this or logoAssetId, not both") String logoUrl,
                                    @Schema(description = "Id of an uploaded asset used as the logo; send this or logoUrl, not both") Long logoAssetId,
                                    @Schema(description = "SINGLE_ELIMINATION, DOUBLE_ELIMINATION, ROUND_ROBIN, SWISS, FREE_FOR_ALL or OTHER") String bracketType,
                                    @Schema(description = "What happened at the tournament") String summary,
                                    @Schema(description = "Day the tournament was played") LocalDate heldOn,
                                    @Schema(description = "Send true only to store heldOn as an estimate. Omitted or false marks the date as real (replaces an estimate)")
                                    Boolean heldOnEstimated) {}

    public record PlacementDto(int place, long playerId, String playerName, String teamName) {}
    public record PlacementRequest(int place, long playerId, String teamName) {}
    public record PlacementsRequest(@jakarta.validation.constraints.NotNull List<PlacementRequest> placements) {}

    private static final String SELECT = """
        SELECT t.id, t.name, t.challonge_url, t.organizer, t.rules, t.logo_asset_id, t.bracket_type, t.summary, t.held_on, t.held_on_estimated,
               COALESCE((SELECT array_to_string(array_agg(l.format_code ORDER BY l.format_code), ',')
                         FROM tournament_format_links l WHERE l.tournament_id = t.id), '') AS formats
        FROM tournaments t""";

    private final NamedParameterJdbcTemplate jdbc;
    private final AssetService assets;
    private final com.thursdayrl.audit.AuditLog audit;

    public TournamentController(NamedParameterJdbcTemplate jdbc, AssetService assets, com.thursdayrl.audit.AuditLog audit) {
        this.jdbc = jdbc; this.assets = assets; this.audit = audit;
    }

    @GetMapping
    public List<TournamentDto> list(@RequestParam(required = false) String format) {
        var all = jdbc.query(SELECT + " ORDER BY t.held_on DESC NULLS LAST, t.name", (rs, i) -> map(rs));
        if (format == null || format.isBlank()) return all;
        return all.stream().filter(t -> t.formats().contains(format.toUpperCase())).toList();
    }

    @GetMapping("/{id}")
    public TournamentDto get(@PathVariable long id) {
        var l = jdbc.query(SELECT + " WHERE t.id = :id", Map.of("id", id), (rs, i) -> map(rs));
        if (l.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "tournament " + id);
        return l.get(0);
    }

    @PostMapping
    @Transactional
    @ResponseStatus(HttpStatus.CREATED)
    public TournamentDto create(@Valid @RequestBody TournamentRequest r) {
        Integer dup = jdbc.queryForObject("SELECT COUNT(*) FROM tournaments WHERE lower(name) = lower(:n)",
                Map.of("n", r.name().trim()), Integer.class);
        if (dup != null && dup > 0) throw new ResponseStatusException(HttpStatus.CONFLICT, "tournament name exists");
        checkFormats(r.formats());
        Long id = audit.track("tournaments", List.of("id"), "lower(name) = lower(:n)", Map.of("n", r.name().trim()), () ->
            jdbc.queryForObject("""
            INSERT INTO tournaments (name, challonge_url, organizer, rules, logo_asset_id, bracket_type, summary, held_on, held_on_estimated)
            VALUES (:n, :u, :o, :r, :a, :b, :s, :d, :e) RETURNING id""", params(r), Long.class));
        setFormats(id, r.formats());
        return get(id);
    }

    @PutMapping("/{id}")
    @Transactional
    public TournamentDto update(@PathVariable long id, @Valid @RequestBody TournamentRequest r) {
        get(id);
        checkFormats(r.formats());
        audit.track("tournaments", List.of("id"), "id = :id", Map.of("id", id), () ->
        jdbc.update("""
            UPDATE tournaments SET name = :n, challonge_url = :u, organizer = :o, rules = :r,
                   logo_asset_id = :a, bracket_type = :b, summary = :s, held_on = :d, held_on_estimated = :e WHERE id = :id""", params(r).addValue("id", id)));
        setFormats(id, r.formats());
        return get(id);
    }

    /** Podium of a tournament, one row per player (a pair or team is listed as its members). */
    @GetMapping("/{id}/placements")
    public List<PlacementDto> placements(@PathVariable long id) {
        get(id);
        return jdbc.query("""
            SELECT tp.place, tp.player_id, p.name, tp.team_name FROM tournament_placements tp
            JOIN players p ON p.id = tp.player_id WHERE tp.tournament_id = :id ORDER BY tp.place, p.name""",
            Map.of("id", id), (rs, i) -> new PlacementDto(rs.getInt("place"), rs.getLong("player_id"),
                    rs.getString("name"), rs.getString("team_name")));
    }

    /** Replaces the whole podium. Feeds the Cruz Azul (place 2) and Tournament Champion (place 1) records. */
    @PutMapping("/{id}/placements")
    @Transactional
    public List<PlacementDto> setPlacements(@PathVariable long id, @Valid @RequestBody PlacementsRequest r) {
        get(id);
        for (PlacementRequest pr : r.placements()) {
            if (pr.place() < 1 || pr.place() > 3) throw new IllegalArgumentException("place must be 1, 2 or 3");
            Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM players WHERE id = :p", Map.of("p", pr.playerId()), Integer.class);
            if (n == null || n == 0) throw new IllegalArgumentException("unknown player " + pr.playerId());
        }
        audit.track("tournament_placements", List.of("id"), "tournament_id = :t", Map.of("t", id), () -> {
            jdbc.update("DELETE FROM tournament_placements WHERE tournament_id = :t", Map.of("t", id));
            for (PlacementRequest pr : r.placements()) {
                jdbc.update("""
                    INSERT INTO tournament_placements (tournament_id, place, player_id, team_name) VALUES (:t, :pl, :p, :n)
                    ON CONFLICT DO NOTHING""", new MapSqlParameterSource().addValue("t", id).addValue("pl", pr.place())
                        .addValue("p", pr.playerId()).addValue("n", pr.teamName()));
            }
        });
        return placements(id);
    }

    private MapSqlParameterSource params(TournamentRequest r) {
        boolean hasUrl = r.logoUrl() != null && !r.logoUrl().isBlank();
        if (hasUrl && r.logoAssetId() != null) throw new IllegalArgumentException("send logoUrl or logoAssetId, not both");
        Long asset = hasUrl ? assets.registerExternalUrl(r.logoUrl()).getId() : r.logoAssetId();
        if (asset != null && !hasUrl) {
            Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM assets WHERE id = :a", Map.of("a", asset), Integer.class);
            if (n == null || n == 0) throw new IllegalArgumentException("unknown asset " + asset);
        }
        checkChallonge(r.challongeUrl());
        String bracket = r.bracketType() == null || r.bracketType().isBlank() ? null : r.bracketType().trim().toUpperCase();
        if (bracket != null) {
            Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM tournament_bracket_types WHERE code = :c", Map.of("c", bracket), Integer.class);
            if (n == null || n == 0) throw new IllegalArgumentException("unknown bracketType " + r.bracketType()
                    + " (SINGLE_ELIMINATION, DOUBLE_ELIMINATION, ROUND_ROBIN, SWISS, FREE_FOR_ALL, OTHER)");
        }
        return new MapSqlParameterSource().addValue("n", r.name().trim()).addValue("u", r.challongeUrl())
                .addValue("o", r.organizer()).addValue("r", r.rules()).addValue("a", asset).addValue("b", bracket).addValue("s", r.summary()).addValue("d", r.heldOn())
                .addValue("e", r.heldOn() != null && Boolean.TRUE.equals(r.heldOnEstimated()));
    }

    /** A Challonge link must be https on challonge.com (or a subdomain). */
    private static void checkChallonge(String url) {
        if (url == null || url.isBlank()) return;
        try {
            var u = java.net.URI.create(url.trim());
            String h = u.getHost() == null ? "" : u.getHost().toLowerCase();
            if (!"https".equals(u.getScheme()) || !(h.equals("challonge.com") || h.endsWith(".challonge.com")))
                throw new IllegalArgumentException("challongeUrl must be an https challonge.com address");
        } catch (IllegalArgumentException e) {
            throw new IllegalArgumentException("challongeUrl must be an https challonge.com address");
        }
    }

    private void checkFormats(List<String> formats) {
        if (formats == null) return;
        for (String f : formats) {
            Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM tournament_formats WHERE code = :c",
                    Map.of("c", f.toUpperCase()), Integer.class);
            if (n == null || n == 0) throw new IllegalArgumentException("unknown format " + f + " (INDIVIDUAL, PAIRS, TEAMS)");
        }
    }

    private void setFormats(long id, List<String> formats) {
        audit.track("tournament_format_links", List.of("tournament_id", "format_code"), "tournament_id = :t", Map.of("t", id), () -> {
            jdbc.update("DELETE FROM tournament_format_links WHERE tournament_id = :t", Map.of("t", id));
            if (formats == null) return;
            for (String f : formats.stream().map(String::toUpperCase).distinct().toList()) {
                jdbc.update("INSERT INTO tournament_format_links (tournament_id, format_code) VALUES (:t, :f)",
                        Map.of("t", id, "f", f));
            }
        });
    }

    private TournamentDto map(java.sql.ResultSet rs) throws java.sql.SQLException {
        String f = rs.getString("formats");
        Object a = rs.getObject("logo_asset_id");
        return new TournamentDto(rs.getLong("id"), rs.getString("name"),
                f.isEmpty() ? List.of() : List.of(f.split(",")), rs.getString("challonge_url"),
                rs.getString("organizer"), rs.getString("rules"),
                assets.urlFor(a == null ? null : ((Number) a).longValue()),
                a == null ? null : ((Number) a).longValue(), rs.getString("bracket_type"), rs.getString("summary"), rs.getObject("held_on", LocalDate.class),
                rs.getBoolean("held_on_estimated"));
    }
}
