package com.thursdayrl.api;

import com.thursdayrl.assets.Asset;
import com.thursdayrl.assets.AssetService;
import com.thursdayrl.audit.AuditLog;
import com.thursdayrl.ingestion.IngestMatchCommand;
import com.thursdayrl.screenshots.ScreenshotProperties;
import com.thursdayrl.screenshots.ReaderChain;
import com.thursdayrl.audit.Actor;
import java.time.LocalDate;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import java.io.IOException;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

/** Match screenshots: stored through the configured asset provider, optionally read into a draft (never saved by itself). */
@RestController
@RequestMapping("/api/v1/matches")
public class ScreenshotController {

    /**
     * readerStatus: STORED_ONLY | NOT_CONFIGURED | NOTHING_READ | DRAFT. draft is a body you can POST to /matches after checking it.
     * draftId is the persistent draft (see /matches/drafts); duplicate is true when the same externalRef was already stored,
     * in which case nothing new was saved and the existing draft is returned. reader is the engine that read the image.
     */
    public record ScreenshotResultDto(AssetController.AssetDto asset, String mode, String readerStatus, IngestMatchCommand draft,
                                      Long draftId, boolean duplicate, String reader) {}

    private final AssetService assets;
    private final ScreenshotProperties props;
    private final ReaderChain readers;
    private final DraftController drafts;
    private final com.fasterxml.jackson.databind.ObjectMapper mapper;
    private final NamedParameterJdbcTemplate jdbc;
    private final AuditLog audit;

    public ScreenshotController(AssetService assets, ScreenshotProperties props, ReaderChain readers, DraftController drafts,
                                com.fasterxml.jackson.databind.ObjectMapper mapper, NamedParameterJdbcTemplate jdbc, AuditLog audit) {
        this.assets = assets; this.props = props; this.jdbc = jdbc; this.audit = audit;
        this.readers = readers; this.drafts = drafts; this.mapper = mapper;
    }

    /**
     * Store a screenshot and keep it as a persistent draft; in READ_AND_STORE mode also return a draft read from it.
     * externalRef (for example "discord:123") makes the call idempotent. source is the capture channel (SCREENSHOT, DISCORD, MOBILE_APP).
     * playedOn is the day to use when the image does not say it (default: today).
     */
    @PostMapping(path = "/screenshot", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @Transactional
    public ScreenshotResultDto screenshot(@RequestParam("file") MultipartFile file,
                                          @RequestParam(required = false) String externalRef,
                                          @RequestParam(required = false, defaultValue = "SCREENSHOT") String source,
                                          @RequestParam(required = false) LocalDate playedOn,
                                          @RequestParam(required = false) String kind) throws IOException {
        String evidenceKind = DraftController.kindOf(kind);
        String ref = externalRef == null || externalRef.isBlank() ? null : externalRef.trim();
        if (ref != null) {
            var prior = jdbc.queryForList("SELECT id FROM pending_match_uploads WHERE external_ref = :r", Map.of("r", ref), Long.class);
            if (!prior.isEmpty()) return existing(prior.get(0));
        }
        String src = source.trim().toUpperCase();
        Integer known = jdbc.queryForObject("SELECT COUNT(*) FROM ingestion_sources WHERE code = :c", Map.of("c", src), Integer.class);
        if (known == null || known == 0) throw new IllegalArgumentException("unknown source " + source);
        byte[] bytes = file.getBytes();
        Asset asset = assets.upload(bytes, file.getOriginalFilename(), file.getContentType());
        var dto = dto(asset);
        String status = "STORED_ONLY", reader = null;
        IngestMatchCommand draft = null;
        if (props.mode().equals("READ_AND_STORE")) {
            var out = readers.read(bytes, file.getContentType());
            status = out.status(); reader = out.reader(); draft = out.draft();
        }
        LocalDate day = playedOn != null ? playedOn : draft != null && draft.playedOn() != null ? draft.playedOn() : LocalDate.now();
        Long draftId = audit.track("pending_match_uploads", List.of("id"), "image_asset_id = :a", Map.of("a", asset.getId()), () ->
                jdbc.queryForObject("""
                    INSERT INTO pending_match_uploads (match_date, image_asset_id, status, external_ref, source, requested_by)
                    VALUES (:d, :a, 'PENDING', :r, :src, :by) RETURNING id""",
                        new MapSqlParameterSource().addValue("d", day).addValue("a", asset.getId()).addValue("r", ref)
                                .addValue("src", src).addValue("by", Actor.get()), Long.class));
        drafts.addEvidence(draftId, evidenceKind, asset, DraftController.sha256(bytes), reader, draft == null ? null : mapper.valueToTree(draft));
        if (draft != null) {
            // the draft the caller sees is the merged payload (for a first screenshot this is the reading itself)
            var merged = drafts.get(draftId).payload();
            try { if (merged != null) draft = mapper.treeToValue(merged, IngestMatchCommand.class); } catch (com.fasterxml.jackson.core.JsonProcessingException ignored) { }
        }
        return new ScreenshotResultDto(dto, props.mode(), status, draft, draftId, false, reader);
    }

    private ScreenshotResultDto existing(long draftId) {
        var d = drafts.get(draftId);
        IngestMatchCommand draft = null;
        if (d.payload() != null) {
            try { draft = mapper.treeToValue(d.payload(), IngestMatchCommand.class); } catch (com.fasterxml.jackson.core.JsonProcessingException ignored) { }
        }
        var dto = d.imageAssetId() == null ? null : dto(assets.get(d.imageAssetId()));
        return new ScreenshotResultDto(dto, props.mode(), draft != null ? "DRAFT" : "STORED_ONLY", draft, draftId, true, d.reader());
    }

    /** Attach (or replace) the screenshot of an existing match. */
    @PostMapping(path = "/{id}/image", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @Transactional
    @ResponseStatus(HttpStatus.CREATED)
    public AssetController.AssetDto attach(@PathVariable long id, @RequestParam("file") MultipartFile file) throws IOException {
        Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM matches WHERE id = :id AND deleted_at IS NULL", Map.of("id", id), Integer.class);
        if (n == null || n == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "match " + id);
        Asset asset = assets.upload(file.getBytes(), file.getOriginalFilename(), file.getContentType());
        audit.track("matches", List.of("id"), "id = :id", Map.of("id", id), () ->
                jdbc.update("UPDATE matches SET image_asset_id = :a WHERE id = :id", Map.of("a", asset.getId(), "id", id)));
        return dto(asset);
    }

    private AssetController.AssetDto dto(Asset a) {
        return new AssetController.AssetDto(a.getId(), a.getProviderCode(), assets.urlFor(a.getId()), a.getContentType(), a.getSizeBytes());
    }
}
