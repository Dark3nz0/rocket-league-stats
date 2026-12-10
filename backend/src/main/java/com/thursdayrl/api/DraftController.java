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
    private final com.thursdayrl.screenshots.ScreenshotProperties props;
    private final com.thursdayrl.screenshots.ReaderChain readers;

    public DraftController(NamedParameterJdbcTemplate jdbc, AssetService assets, AuditLog audit, ObjectMapper mapper,
                           MatchIngestionPort ingestion, Validator validator,
                           com.thursdayrl.screenshots.ScreenshotProperties props, com.thursdayrl.screenshots.ReaderChain readers) {
        this.jdbc = jdbc; this.assets = assets; this.audit = audit; this.mapper = mapper;
        this.ingestion = ingestion; this.validator = validator; this.props = props; this.readers = readers;
    }

    public record CreateDraftRequest(LocalDate matchDate, String externalRef, String source,
                                     @Schema(description = "Optional partial match body (any IngestMatchCommand fields)") JsonNode payload) {}

    /**
     * Start a draft before its photo exists (type the teams and stats first, add the image later with POST /{id}/image).
     * externalRef makes it idempotent: a second call with the same ref returns the existing draft.
     */
    @PostMapping
    @Transactional
    @ResponseStatus(HttpStatus.CREATED)
    public DraftDto create(@RequestBody(required = false) CreateDraftRequest req) {
        String ref = req == null || req.externalRef() == null || req.externalRef().isBlank() ? null : req.externalRef().trim();
        if (ref != null) {
            var prior = jdbc.queryForList("SELECT id FROM pending_match_uploads WHERE external_ref = :r", Map.of("r", ref), Long.class);
            if (!prior.isEmpty()) return get(prior.get(0));
        }
        String src = req == null || req.source() == null || req.source().isBlank() ? "SCREENSHOT" : req.source().trim().toUpperCase();
        Integer known = jdbc.queryForObject("SELECT COUNT(*) FROM ingestion_sources WHERE code = :c", Map.of("c", src), Integer.class);
        if (known == null || known == 0) throw new IllegalArgumentException("unknown source " + src);
        JsonNode payload = req == null ? null : req.payload();
        boolean hasPayload = payload != null && payload.isObject() && !payload.isEmpty();
        LocalDate day = req != null && req.matchDate() != null ? req.matchDate() : LocalDate.now();
        Long id = audit.track("pending_match_uploads", List.of("id"), "external_ref = :r", Map.of("r", ref == null ? "" : ref), () ->
                jdbc.queryForObject("""
                    INSERT INTO pending_match_uploads (match_date, status, extracted_payload, external_ref, source, requested_by)
                    VALUES (:d, :s, CAST(:p AS jsonb), :r, :src, :by) RETURNING id""",
                        new MapSqlParameterSource().addValue("d", day).addValue("s", hasPayload ? "OCR_READY" : "PENDING")
                                .addValue("p", hasPayload ? toJson(payload) : null).addValue("r", ref).addValue("src", src)
                                .addValue("by", com.thursdayrl.audit.Actor.get()), Long.class));
        return get(id);
    }

    /**
     * Partial update: the fields sent replace the same fields of the stored body, the rest is kept; a field sent as null is
     * removed. Arrays (players) are replaced as a whole. The body is only validated at confirm time, so a half-typed match is fine.
     */
    @PatchMapping("/{id}")
    @Transactional
    public DraftDto patch(@PathVariable long id, @RequestBody JsonNode changes) {
        DraftDto d = requireOpen(id);
        if (changes == null || !changes.isObject()) throw new IllegalArgumentException("body must be a JSON object");
        ObjectNode merged = d.payload() != null && d.payload().isObject() ? ((ObjectNode) d.payload()).deepCopy() : mapper.createObjectNode();
        changes.fields().forEachRemaining(e -> { if (e.getValue().isNull()) merged.remove(e.getKey()); else merged.set(e.getKey(), e.getValue()); });
        LocalDate day;
        try {
            day = merged.hasNonNull("playedOn") ? com.thursdayrl.config.DateRangeConfig.check(LocalDate.parse(merged.get("playedOn").asText())) : null;
        } catch (java.time.format.DateTimeParseException e) {
            throw new IllegalArgumentException("playedOn must be a date like 2026-01-31");
        }
        audit.track("pending_match_uploads", List.of("id"), "id = :id", Map.of("id", id), () ->
                jdbc.update("""
                    UPDATE pending_match_uploads SET extracted_payload = CAST(:p AS jsonb), status = 'OCR_READY',
                           match_date = COALESCE(:d, match_date), updated_at = NOW() WHERE id = :id""",
                        new MapSqlParameterSource().addValue("p", toJson(merged)).addValue("d", day).addValue("id", id)));
        return get(id);
    }

    /**
     * Attach the photo to an open draft. When a reader is configured it reads the image, but whatever was typed already wins:
     * the reader only fills the fields that are still empty (and the players, if none were typed).
     */
    @PostMapping(path = "/{id}/image", consumes = org.springframework.http.MediaType.MULTIPART_FORM_DATA_VALUE)
    @Transactional
    public DraftDto attachImage(@PathVariable long id, @RequestParam("file") org.springframework.web.multipart.MultipartFile file)
            throws java.io.IOException {
        DraftDto d = requireOpen(id);
        byte[] bytes = file.getBytes();
        var asset = assets.upload(bytes, file.getOriginalFilename(), file.getContentType());
        ObjectNode merged = d.payload() != null && d.payload().isObject() ? ((ObjectNode) d.payload()).deepCopy() : mapper.createObjectNode();
        String reader = null;
        if (props.mode().equals("READ_AND_STORE")) {
            var out = readers.read(bytes, file.getContentType());
            reader = out.reader();
            if (out.draft() != null) {
                ObjectNode read = (ObjectNode) mapper.valueToTree(out.draft());
                read.fields().forEachRemaining(e -> {
                    if (e.getValue().isNull() || merged.hasNonNull(e.getKey())) return;
                    if (e.getValue().isArray() && e.getValue().isEmpty()) return;
                    merged.set(e.getKey(), e.getValue());
                });
            }
        }
        final String readerCode = reader;
        final boolean hasPayload = !merged.isEmpty();
        audit.track("pending_match_uploads", List.of("id"), "id = :id", Map.of("id", id), () ->
                jdbc.update("""
                    UPDATE pending_match_uploads SET image_asset_id = :a, reader_code = COALESCE(:rc, reader_code),
                           extracted_payload = CAST(:p AS jsonb), status = CASE WHEN :has THEN 'OCR_READY' ELSE status END,
                           updated_at = NOW() WHERE id = :id""",
                        new MapSqlParameterSource().addValue("a", asset.getId()).addValue("rc", readerCode)
                                .addValue("p", hasPayload ? toJson(merged) : null).addValue("has", hasPayload).addValue("id", id)));
        return get(id);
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
        if (!source.isObject()) throw new IllegalArgumentException("the match body must be a JSON object");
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
        // lock the row so two confirms of the same draft cannot both create a match
        jdbc.query("SELECT id FROM pending_match_uploads WHERE id = :id FOR UPDATE", Map.of("id", id), (rs, i) -> rs.getLong(1));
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
                    asset, asset == null ? null : assets.urlFor(asset), payload == null ? null : mapper.readTree(payload),
                    m == null ? null : ((Number) m).longValue(), rs.getObject("uploaded_at", OffsetDateTime.class),
                    rs.getObject("updated_at", OffsetDateTime.class));
        } catch (com.fasterxml.jackson.core.JsonProcessingException e) {
            throw new IllegalStateException(e);
        }
    }
}
