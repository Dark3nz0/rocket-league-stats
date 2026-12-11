package com.thursdayrl.api;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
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
import java.util.HashMap;
import java.util.List;
import java.util.Set;
import java.util.function.Function;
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
                           JsonNode payload, Long resultingMatchId, OffsetDateTime uploadedAt, OffsetDateTime updatedAt,
                           @Schema(description = "Screenshots attached to this draft, oldest first (only on GET /{id})") List<EvidenceDto> evidence,
                           @Schema(description = "Which layers feed the payload: typed, scoreboard, roster (only on GET /{id})") List<String> sources,
                           @Schema(description = "Disagreements between typed values and screenshots (only on GET /{id}); the higher source already won") List<String> conflicts) {}

    public record EvidenceDto(long id, String kind, String reader, Long imageAssetId, String imageUrl, OffsetDateTime at) {}

    private static final String SELECT = """
        SELECT id, status, external_ref, source, reader_code, requested_by, match_date, image_asset_id,
               extracted_payload::text AS payload, resulting_match_id, uploaded_at, updated_at
        FROM pending_match_uploads""";

    private final NamedParameterJdbcTemplate jdbc;
    private final AssetService assets;
    private final AuditLog audit;
    private final ObjectMapper mapper;
    private final org.springframework.transaction.support.TransactionTemplate tx;
    private final MatchIngestionPort ingestion;
    private final Validator validator;
    private final com.thursdayrl.screenshots.ScreenshotProperties props;
    private final com.thursdayrl.screenshots.ReaderChain readers;

    public DraftController(NamedParameterJdbcTemplate jdbc, AssetService assets, AuditLog audit, ObjectMapper mapper,
                           MatchIngestionPort ingestion, Validator validator,
                           com.thursdayrl.screenshots.ScreenshotProperties props, com.thursdayrl.screenshots.ReaderChain readers,
                           org.springframework.transaction.PlatformTransactionManager txm) {
        this.tx = new org.springframework.transaction.support.TransactionTemplate(txm);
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
                    INSERT INTO pending_match_uploads (match_date, status, extracted_payload, manual_payload, external_ref, source, requested_by)
                    VALUES (:d, :s, CAST(:p AS jsonb), CAST(:p AS jsonb), :r, :src, :by) RETURNING id""",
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
        JsonNode typed = manual(id);
        ObjectNode merged = typed != null && typed.isObject() ? ((ObjectNode) typed).deepCopy() : mapper.createObjectNode();
        changes.fields().forEachRemaining(e -> {
            if (e.getValue().isNull()) merged.remove(e.getKey());
            else if (e.getKey().equals("players") && e.getValue().isArray()) merged.set("players", typedPlayers(e.getValue(), typed, d.payload()));
            else merged.set(e.getKey(), e.getValue());
        });
        LocalDate day;
        try {
            day = merged.hasNonNull("playedOn") ? com.thursdayrl.config.DateRangeConfig.check(LocalDate.parse(merged.get("playedOn").asText())) : null;
        } catch (java.time.format.DateTimeParseException e) {
            throw new IllegalArgumentException("playedOn must be a date like 2026-01-31");
        }
        audit.track("pending_match_uploads", List.of("id"), "id = :id", Map.of("id", id), () ->
                jdbc.update("""
                    UPDATE pending_match_uploads SET manual_payload = CAST(:p AS jsonb),
                           match_date = COALESCE(:d, match_date), updated_at = NOW() WHERE id = :id""",
                        new MapSqlParameterSource().addValue("p", toJson(merged)).addValue("d", day).addValue("id", id)));
        recompute(id);
        return get(id);
    }

    /**
     * Attach a screenshot to an open draft as evidence. kind=SCOREBOARD (default) is the final table; kind=ROSTER is the
     * screenshot taken when the game starts (names, sides and bots only, its numbers are ignored); AUTO lets the reading decide.
     * When a reader is configured it reads the image, but the reading runs OUTSIDE any transaction or lock (it can take a
     * minute), and only the short database work is transactional. Typed values always win, then the final scoreboard, then the
     * roster. The same image sent twice to one draft is stored once; sent again with another explicit kind, it is relabelled.
     */
    @PostMapping(path = "/{id}/image", consumes = org.springframework.http.MediaType.MULTIPART_FORM_DATA_VALUE)
    public DraftDto attachImage(@PathVariable long id, @RequestParam("file") org.springframework.web.multipart.MultipartFile file,
                                @RequestParam(required = false) String kind) throws java.io.IOException {
        String k = kindOf(kind);
        byte[] bytes = file.getBytes();
        String sha = sha256(bytes);
        DraftDto probe = get(id);                       // 404 for an unknown draft before spending time on OCR
        if (probe.status().equals("COMPLETED") || probe.status().equals("DISCARDED")) throw new ResponseStatusException(HttpStatus.CONFLICT, "draft " + id + " is already " + probe.status());
        Reading r = jdbc.queryForList("SELECT id FROM draft_evidence WHERE draft_id = :d AND sha256 = :h", Map.of("d", id, "h", sha), Long.class).isEmpty()
                ? read(bytes, file.getContentType()) : null;
        return tx.execute(s -> store(id, k, sha, file, bytes, r));
    }

    private record Reading(String reader, JsonNode draft) {}

    /** The slow part: run the configured readers. No transaction, no lock. */
    private Reading read(byte[] bytes, String contentType) {
        if (!props.mode().equals("READ_AND_STORE")) return new Reading(null, null);
        var out = readers.read(bytes, contentType);
        return new Reading(out.reader(), out.draft() == null ? null : mapper.valueToTree(out.draft()));
    }

    private DraftDto store(long id, String k, String sha, org.springframework.web.multipart.MultipartFile file, byte[] bytes, Reading r) {
        requireOpen(id);
        var same = jdbc.query("SELECT id, kind FROM draft_evidence WHERE draft_id = :d AND sha256 = :h", Map.of("d", id, "h", sha), (rs, i) -> new Object[]{rs.getLong(1), rs.getString(2)});
        if (!same.isEmpty()) {
            if (!k.equals("AUTO") && !k.equals(same.get(0)[1])) {
                jdbc.update("UPDATE draft_evidence SET kind = :k WHERE id = :e", Map.of("k", k, "e", same.get(0)[0]));
                recompute(id);
            }
            return get(id);
        }
        Reading reading = r != null ? r : new Reading(null, null);   // a concurrent identical upload won the race: nothing was read, store plainly
        try {
            var asset = assets.upload(bytes, file.getOriginalFilename(), file.getContentType());
            addEvidence(id, k, asset, sha, reading.reader(), reading.draft());
        } catch (java.io.IOException e) { throw new IllegalStateException(e); }
        return get(id);
    }

    private static final String OPEN = "status IN ('PENDING', 'OCR_READY')";

    /** The open draft (nobody plays two games at once, so there is at most one that matters): the latest, optionally of one day. */
    @GetMapping("/open")
    public DraftDto open(@RequestParam(required = false) LocalDate date) {
        Long id = openId(date);
        if (id == null) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "no open draft" + (date == null ? "" : " on " + date));
        return get(id);
    }

    private Long openId(LocalDate date) {
        var ids = date == null
                ? jdbc.queryForList("SELECT id FROM pending_match_uploads WHERE " + OPEN + " ORDER BY id DESC LIMIT 1", Map.of(), Long.class)
                : jdbc.queryForList("SELECT id FROM pending_match_uploads WHERE " + OPEN + " AND match_date = :d ORDER BY id DESC LIMIT 1", Map.of("d", date), Long.class);
        return ids.isEmpty() ? null : ids.get(0);
    }

    /** Serialises "find or create the open draft" so two clients do not each create one. */
    private long openOrCreate(LocalDate date, String source, String by) {
        jdbc.queryForObject("SELECT pg_advisory_xact_lock(7001)::text", Map.of(), String.class);
        Long id = openId(date);
        if (id != null) return id;
        String src = source == null || source.isBlank() ? "SCREENSHOT" : source.trim().toUpperCase();
        Integer known = jdbc.queryForObject("SELECT COUNT(*) FROM ingestion_sources WHERE code = :c", Map.of("c", src), Integer.class);
        if (known == null || known == 0) throw new IllegalArgumentException("unknown source " + source);
        return audit.track("pending_match_uploads", List.of("id"), "external_ref = :r", Map.of("r", ""), () ->
                jdbc.queryForObject("""
                    INSERT INTO pending_match_uploads (match_date, status, source, requested_by) VALUES (:d, 'PENDING', :src, :by) RETURNING id""",
                        new MapSqlParameterSource().addValue("d", date).addValue("src", src).addValue("by", by), Long.class));
    }

    public record OpenDraftRequest(LocalDate matchDate, String source) {}

    /** Get the open draft of the day, or start an empty one. Chat bots and apps call this instead of remembering draft ids. */
    @PostMapping("/open")
    @Transactional
    public DraftDto openOrStart(@RequestBody(required = false) OpenDraftRequest req) {
        LocalDate day = req != null && req.matchDate() != null ? req.matchDate() : LocalDate.now();
        return get(openOrCreate(day, req == null ? null : req.source(), com.thursdayrl.audit.Actor.get()));
    }

    /**
     * Attach a screenshot to the open draft of the day (started if there is none). kind defaults to AUTO: a reading with nothing
     * scored is taken as the roster screenshot, anything else as the final table. The caller needs no draft id.
     */
    @PostMapping(path = "/open/image", consumes = org.springframework.http.MediaType.MULTIPART_FORM_DATA_VALUE)
    public DraftDto openImage(@RequestParam("file") org.springframework.web.multipart.MultipartFile file,
                              @RequestParam(required = false) LocalDate date, @RequestParam(required = false) String source,
                              @RequestParam(required = false, defaultValue = "AUTO") String kind) throws java.io.IOException {
        LocalDate day = date != null ? date : LocalDate.now();
        long id = tx.execute(s -> openOrCreate(day, source, com.thursdayrl.audit.Actor.get()));   // the lock is held only for this
        return attachImage(id, file, kind);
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
        DraftDto d = l.get(0);
        var evidence = jdbc.query("SELECT id, kind, reader_code, image_asset_id, created_at FROM draft_evidence WHERE draft_id = :id ORDER BY id",
                Map.of("id", id), (rs, i) -> {
                    Object a = rs.getObject("image_asset_id");
                    Long asset = a == null ? null : ((Number) a).longValue();
                    return new EvidenceDto(rs.getLong("id"), rs.getString("kind"), rs.getString("reader_code"), asset, asset == null ? null : assets.urlFor(asset),
                            rs.getObject("created_at", OffsetDateTime.class));
                });
        List<String> conflicts = d.status().equals("PENDING") && evidence.isEmpty() ? List.of() : computed(id).conflicts();
        List<String> sources = new java.util.ArrayList<>();
        JsonNode typed = manual(id);
        if (typed != null && typed.isObject() && !typed.isEmpty()) sources.add("typed");
        if (latest(id, "SCOREBOARD") != null && latest(id, "SCOREBOARD").payload() != null) sources.add("scoreboard");
        if (latest(id, "ROSTER") != null && latest(id, "ROSTER").payload() != null) sources.add("roster");
        return new DraftDto(d.id(), d.status(), d.externalRef(), d.source(), d.reader(), d.requestedBy(), d.matchDate(), d.imageAssetId(),
                d.imageUrl(), d.payload(), d.resultingMatchId(), d.uploadedAt(), d.updatedAt(), evidence, sources, conflicts);
    }

    // ---- layers: typed (manual_payload) > final scoreboard evidence > roster evidence, merged by DraftMerge into extracted_payload ----

    public static String sha256(byte[] bytes) {
        try {
            return java.util.HexFormat.of().formatHex(java.security.MessageDigest.getInstance("SHA-256").digest(bytes));
        } catch (java.security.NoSuchAlgorithmException e) { throw new IllegalStateException(e); }
    }

    private Function<String, String> canon() {
        Map<String, String> alias = new HashMap<>();
        jdbc.query("SELECT lower(a.alias) AS al, lower(p.name) AS nm FROM player_aliases a JOIN players p ON p.id = a.player_id",
                rs -> { alias.put(rs.getString("al"), rs.getString("nm")); });
        return n -> { String k = n.trim().toLowerCase(); return alias.getOrDefault(k, k); };
    }

    private static final Set<String> NUMBERS = Set.of("points", "goals", "assists", "saves", "shots", "ownGoals");

    /**
     * A client that edits a draft sends the whole players list back, including numbers it only got from a screenshot. Only what
     * a person really typed may become a typed value, otherwise the first bot command would freeze the roster screenshot's zeros
     * over the final scoreboard. A field is kept when it is a name or side, was typed before, or differs from what the draft
     * already shows (a missing value counts as 0 / false).
     */
    private ArrayNode typedPlayers(JsonNode incoming, JsonNode typedBefore, JsonNode shown) {
        Function<String, String> canon = canon();
        Map<String, JsonNode> was = new HashMap<>(), eff = new HashMap<>();
        Map<String, Integer> seenWas = new HashMap<>(), seenEff = new HashMap<>();
        if (typedBefore != null && typedBefore.path("players").isArray()) for (JsonNode p : typedBefore.get("players")) if (p.hasNonNull("playerName")) was.put(DraftMerge.rowKey(canon.apply(p.get("playerName").asText()), p, seenWas), p);
        if (shown != null && shown.path("players").isArray()) for (JsonNode p : shown.get("players")) if (p.hasNonNull("playerName")) eff.put(DraftMerge.rowKey(canon.apply(p.get("playerName").asText()), p, seenEff), p);
        Map<String, Integer> seenIn = new HashMap<>();
        ArrayNode out = mapper.createArrayNode();
        for (JsonNode p : incoming) {
            if (!p.isObject() || !p.hasNonNull("playerName")) { out.add(p); continue; }
            String key = DraftMerge.rowKey(canon.apply(p.get("playerName").asText()), p, seenIn);
            JsonNode before = was.get(key), now = eff.get(key);
            ObjectNode row = mapper.createObjectNode();
            p.fields().forEachRemaining(e -> {
                String f = e.getKey();
                JsonNode v = e.getValue();
                boolean typedBeforeField = before != null && before.has(f);
                JsonNode shownValue = now == null ? null : now.get(f);
                boolean sameAsShown = NUMBERS.contains(f) ? v.asLong(0) == (shownValue == null ? 0 : shownValue.asLong(0))
                        : f.equals("mvp") || f.equals("bot") ? v.asBoolean(false) == (shownValue != null && shownValue.asBoolean(false))
                        : false;
                if (f.equals("playerName") || f.equals("side") || typedBeforeField || !sameAsShown) { if (!v.isNull()) row.set(f, v); }
            });
            out.add(row);
        }
        return out;
    }

    private JsonNode jsonOrNull(String s) {
        try { return s == null ? null : mapper.readTree(s); } catch (com.fasterxml.jackson.core.JsonProcessingException e) { throw new IllegalStateException(e); }
    }

    private JsonNode manual(long id) {
        return jsonOrNull(jdbc.queryForObject("SELECT manual_payload::text FROM pending_match_uploads WHERE id = :id", Map.of("id", id), String.class));
    }

    private record Layer(JsonNode payload, Long assetId, String reader) {}

    private Layer latest(long id, String kind) {
        var l = jdbc.query("SELECT payload::text AS p, image_asset_id, reader_code FROM draft_evidence WHERE draft_id = :id AND kind = :k ORDER BY id DESC LIMIT 1",
                Map.of("id", id, "k", kind), (rs, i) -> {
                    Object a = rs.getObject("image_asset_id");
                    return new Layer(jsonOrNull(rs.getString("p")), a == null ? null : ((Number) a).longValue(), rs.getString("reader_code"));
                });
        return l.isEmpty() ? null : l.get(0);
    }

    private DraftMerge.Result computed(long id) {
        Layer board = latest(id, "SCOREBOARD"), roster = latest(id, "ROSTER");
        return DraftMerge.merge(mapper, manual(id), board == null ? null : board.payload(), roster == null ? null : roster.payload(), canon());
    }

    /** Recompute extracted_payload, status, image and reader of a draft from its layers. */
    private void recompute(long id) {
        Layer board = latest(id, "SCOREBOARD"), roster = latest(id, "ROSTER");
        var r = DraftMerge.merge(mapper, manual(id), board == null ? null : board.payload(), roster == null ? null : roster.payload(), canon());
        Layer main = board != null ? board : roster;
        boolean has = !r.payload().isEmpty();
        audit.track("pending_match_uploads", List.of("id"), "id = :id", Map.of("id", id), () ->
                jdbc.update("""
                    UPDATE pending_match_uploads SET extracted_payload = CAST(:p AS jsonb),
                           status = CASE WHEN :has THEN 'OCR_READY' ELSE 'PENDING' END,
                           image_asset_id = :img, reader_code = :rc, updated_at = NOW()
                    WHERE id = :id""",
                        new MapSqlParameterSource().addValue("p", has ? toJson(r.payload()) : null).addValue("has", has)
                                .addValue("img", main == null ? null : main.assetId()).addValue("rc", main == null ? null : main.reader()).addValue("id", id)));
    }

    /** Append a screenshot as evidence (kind ROSTER or SCOREBOARD) and recompute the draft. reading is the raw reader output or null. */
    public void addEvidence(long draftId, String kind, com.thursdayrl.assets.Asset asset, String sha, String readerCode, JsonNode reading) {
        kind = resolveKind(kind, reading);
        jdbc.update("""
            INSERT INTO draft_evidence (draft_id, kind, image_asset_id, sha256, reader_code, payload, created_by)
            VALUES (:d, :k, :a, :h, :rc, CAST(:p AS jsonb), :by)""",
                new MapSqlParameterSource().addValue("d", draftId).addValue("k", kind).addValue("a", asset.getId()).addValue("h", sha)
                        .addValue("rc", readerCode).addValue("p", reading == null ? null : toJson(reading)).addValue("by", com.thursdayrl.audit.Actor.get()));
        recompute(draftId);
    }

    /** Remove one screenshot from an open draft (a wrong or duplicated picture); the payload is recomputed from what is left. */
    @DeleteMapping("/{id}/evidence/{evidenceId}")
    @Transactional
    public DraftDto removeEvidence(@PathVariable long id, @PathVariable long evidenceId) {
        requireOpen(id);
        int n = jdbc.update("DELETE FROM draft_evidence WHERE id = :e AND draft_id = :d", Map.of("e", evidenceId, "d", id));
        if (n == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "evidence " + evidenceId + " of draft " + id);
        recompute(id);
        return get(id);
    }

    public static String kindOf(String kind) {
        String k = kind == null || kind.isBlank() ? "SCOREBOARD" : kind.trim().toUpperCase();
        if (!k.equals("ROSTER") && !k.equals("SCOREBOARD") && !k.equals("AUTO")) throw new IllegalArgumentException("kind must be ROSTER, SCOREBOARD or AUTO");
        return k;
    }

    /** AUTO: a reading with nothing scored (0-0, every number zero) is the roster screenshot, anything else the final table. */
    static String resolveKind(String kind, JsonNode reading) {
        if (!kind.equals("AUTO")) return kind;
        if (reading == null || !reading.path("players").isArray() || reading.path("players").isEmpty()) return "SCOREBOARD";
        if (reading.path("blueScore").asInt(0) != 0 || reading.path("orangeScore").asInt(0) != 0) return "SCOREBOARD";
        for (JsonNode p : reading.get("players")) {
            for (String f : List.of("points", "goals", "assists", "saves", "shots")) if (p.path(f).asInt(0) != 0) return "SCOREBOARD";
        }
        return "ROSTER";
    }

    /** Replace the match body of a draft (a correction). The body is validated like POST /matches. */
    @PutMapping("/{id}")
    @Transactional
    public DraftDto update(@PathVariable long id, @Valid @RequestBody IngestMatchCommand body) {
        requireOpen(id);
        audit.track("pending_match_uploads", List.of("id"), "id = :id", Map.of("id", id), () ->
                jdbc.update("""
                    UPDATE pending_match_uploads SET manual_payload = CAST(:p AS jsonb),
                           match_date = COALESCE(:d, match_date), updated_at = NOW() WHERE id = :id""",
                        new MapSqlParameterSource().addValue("p", toJson(body)).addValue("d", body.playedOn()).addValue("id", id)));
        recompute(id);
        return get(id);
    }

    private IngestMatchCommand buildCommand(DraftDto d, JsonNode corrections) {
        long id = d.id();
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
        return cmd;
    }

    public record DryRunDto(boolean persisted, String playedOn, String gameMode, int blueScore, int orangeScore,
                            String blueTeamName, String orangeTeamName, List<String> players,
                            String champion, boolean crowned, String note) {}

    /** Run the whole ingestion for the draft inside a transaction that is always rolled back; the draft stays open. */
    @PostMapping("/{id}/dry-run")
    @Transactional
    public DryRunDto dryRun(@PathVariable long id, @RequestBody(required = false) JsonNode corrections) {
        DraftDto d = requireOpen(id);
        IngestMatchCommand cmd = buildCommand(d, corrections);
        IngestResult r = ingestion.ingest(cmd);
        var m = r.match();
        List<String> names = m.getStats().stream().map(x -> x.getPlayer().getName() + (x.getPlayer().isBot() ? " (bot)" : "")).toList();
        var c = r.crowning();
        DryRunDto out = new DryRunDto(false, String.valueOf(m.getPlayedOn()), String.valueOf(m.getGameMode()), m.getBlueScore(),
                m.getOrangeScore(), m.getBlueTeamName(), m.getOrangeTeamName(), names,
                c == null ? null : c.teamLabel(), c != null, "dry run: nothing was saved");
        org.springframework.transaction.interceptor.TransactionAspectSupport.currentTransactionStatus().setRollbackOnly();
        return out;
    }

    /** Turn the draft into a match. Optional body = last corrections; without it the stored payload is used. */
    @PostMapping("/{id}/confirm")
    @Transactional
    public DraftDto confirm(@PathVariable long id, @RequestBody(required = false) JsonNode corrections) {
        DraftDto d = requireOpen(id);
        IngestMatchCommand cmd = buildCommand(d, corrections);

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
                    rs.getObject("updated_at", OffsetDateTime.class), List.of(), List.of(), List.of());
        } catch (com.fasterxml.jackson.core.JsonProcessingException e) {
            throw new IllegalStateException(e);
        }
    }
}
