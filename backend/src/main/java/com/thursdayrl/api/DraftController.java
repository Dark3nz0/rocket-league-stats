package com.thursdayrl.api;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.thursdayrl.assets.AssetService;
import com.thursdayrl.audit.AuditLog;
import com.thursdayrl.ingestion.IngestMatchCommand;
import com.thursdayrl.ingestion.IngestResult;
import com.thursdayrl.ingestion.MatchIngestionPort;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.ConstraintViolationException;
import jakarta.validation.Valid;
import jakarta.validation.Validator;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

/**
 * Drafts: a stored screenshot waiting to become a match. Persistent, so a chat bot or the mobile page can restart
 * without losing work. Lifecycle: PENDING (image only) -> OCR_READY (a payload exists) -> COMPLETED (match created)
 * or DISCARDED.
 */
@RestController
@RequestMapping("/api/v1/matches/drafts")
public class DraftController {

    public record DraftDto(long id, String status, String externalRef, String source, String reader, String requestedBy,
                           LocalDate matchDate, Long imageAssetId, String imageUrl,
                           @Schema(description = "Match body to check and confirm; null while nothing has been read or typed")
                           JsonNode payload, Long resultingMatchId, OffsetDateTime uploadedAt, OffsetDateTime updatedAt) {}

    private static final String SELECT = """
        SELECT id, status, external_ref, source, reader_code, requested_by, match_date, image_asset_id,
               extracted_payload::text AS payload, resulting_match_id, uploaded_at, updated_at
        FROM pending_match_uploads""";

    private final NamedParameterJdbcTemplate jdbc;
    private final AssetService assets;
    private final AuditLog audit;
    private final ObjectMapper mapper;
    private final MatchIngestionPort ingestion;
    private final Validator validator;

    public DraftController(NamedParameterJdbcTemplate jdbc, AssetService assets, AuditLog audit, ObjectMapper mapper,
                           MatchIngestionPort ingestion, Validator validator) {
        this.jdbc = jdbc; this.assets = assets; this.audit = audit; this.mapper = mapper;
        this.ingestion = ingestion; this.validator = validator;
    }

    @GetMapping
    public List<DraftDto> list(@RequestParam(required = false) String status) {
        if (status == null || status.isBlank()) {
            return jdbc.query(SELECT + " ORDER BY id DESC LIMIT 100", (rs, i) -> map(rs));
        }
        return jdbc.query(SELECT + " WHERE status = :s ORDER BY id DESC LIMIT 100", Map.of("s", status.toUpperCase()), (rs, i) -> map(rs));
    }

    @GetMapping("/{id}")
    public DraftDto get(@PathVariable long id) {
        var l = jdbc.query(SELECT + " WHERE id = :id", Map.of("id", id), (rs, i) -> map(rs));
        if (l.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "draft " + id);
        return l.get(0);
    }

    /** Replace the match body of a draft (a correction). The body is validated like POST /matches. */
    @PutMapping("/{id}")
    @Transactional
    public DraftDto update(@PathVariable long id, @Valid @RequestBody IngestMatchCommand body) {
        requireOpen(id);
        audit.track("pending_match_uploads", List.of("id"), "id = :id", Map.of("id", id), () ->
                jdbc.update("""
                    UPDATE pending_match_uploads SET extracted_payload = CAST(:p AS jsonb), status = 'OCR_READY',
                           match_date = COALESCE(:d, match_date), updated_at = NOW() WHERE id = :id""",
                        new MapSqlParameterSource().addValue("p", toJson(body)).addValue("d", body.playedOn()).addValue("id", id)));
        return get(id);
    }

    /** Turn the draft into a match. Optional body = last corrections; without it the stored payload is used. */
    @PostMapping("/{id}/confirm")
    @Transactional
    public DraftDto confirm(@PathVariable long id, @RequestBody(required = false) JsonNode corrections) {
        DraftDto d = requireOpen(id);
        JsonNode source = corrections != null && !corrections.isNull() && !corrections.isEmpty() ? corrections : d.payload();
        if (source == null || source.isNull()) throw new IllegalArgumentException("draft " + id + " has no match data yet; PUT it first");
        ObjectNode n = ((ObjectNode) source).deepCopy();
        if (!n.hasNonNull("playedOn") && d.matchDate() != null) n.put("playedOn", d.matchDate().toString());
        if (!n.hasNonNull("imageAssetId") && d.imageAssetId() != null) n.put("imageAssetId", d.imageAssetId());
        if (!n.hasNonNull("ingestionSource")) n.put("ingestionSource", d.source());
        if (!n.hasNonNull("externalMatchId") && d.externalRef() != null) n.put("externalMatchId", d.externalRef());
        IngestMatchCommand cmd;
        try {
            cmd = mapper.treeToValue(n, IngestMatchCommand.class);
        } catch (com.fasterxml.jackson.core.JsonProcessingException e) {
            throw new IllegalArgumentException("draft body is not a valid match: " + e.getOriginalMessage());
        }
        var violations = validator.validate(cmd);
        if (!violations.isEmpty()) throw new ConstraintViolationException(violations);
        IngestResult result = ingestion.ingest(cmd);
        long matchId = result.match().getId();
        audit.track("pending_match_uploads", List.of("id"), "id = :id", Map.of("id", id), () ->
                jdbc.update("""
                    UPDATE pending_match_uploads SET status = 'COMPLETED', resulting_match_id = :m, updated_at = NOW()
                    WHERE id = :id""", Map.of("m", matchId, "id", id)));
        return get(id);
    }

    @PostMapping("/{id}/discard")
    @Transactional
    public DraftDto discard(@PathVariable long id) {
        requireOpen(id);
        audit.track("pending_match_uploads", List.of("id"), "id = :id", Map.of("id", id), () ->
                jdbc.update("UPDATE pending_match_uploads SET status = 'DISCARDED', updated_at = NOW() WHERE id = :id", Map.of("id", id)));
        return get(id);
    }

    private DraftDto requireOpen(long id) {
        DraftDto d = get(id);
        if (d.status().equals("COMPLETED") || d.status().equals("DISCARDED")) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "draft " + id + " is already " + d.status());
        }
        return d;
    }

    private String toJson(Object o) {
        try { return mapper.writeValueAsString(o); } catch (com.fasterxml.jackson.core.JsonProcessingException e) { throw new IllegalStateException(e); }
    }

    private DraftDto map(java.sql.ResultSet rs) throws java.sql.SQLException {
        String payload = rs.getString("payload");
        Object a = rs.getObject("image_asset_id");
        Long asset = a == null ? null : ((Number) a).longValue();
        Object m = rs.getObject("resulting_match_id");
        try {
            return new DraftDto(rs.getLong("id"), rs.getString("status"), rs.getString("external_ref"), rs.getString("source"),
                    rs.getString("reader_code"), rs.getString("requested_by"), rs.getObject("match_date", LocalDate.class),
                    asset, assets.urlFor(asset), payload == null ? null : mapper.readTree(payload),
                    m == null ? null : ((Number) m).longValue(), rs.getObject("uploaded_at", OffsetDateTime.class),
                    rs.getObject("updated_at", OffsetDateTime.class));
        } catch (com.fasterxml.jackson.core.JsonProcessingException e) {
            throw new IllegalStateException(e);
        }
    }
}
