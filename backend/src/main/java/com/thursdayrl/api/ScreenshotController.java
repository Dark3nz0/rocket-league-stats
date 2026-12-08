package com.thursdayrl.api;

import com.thursdayrl.assets.Asset;
import com.thursdayrl.assets.AssetService;
import com.thursdayrl.audit.AuditLog;
import com.thursdayrl.ingestion.IngestMatchCommand;
import com.thursdayrl.screenshots.ScreenshotProperties;
import com.thursdayrl.screenshots.ScreenshotReader;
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

    /** readerStatus: STORED_ONLY | NOT_CONFIGURED | NOTHING_READ | DRAFT. draft is a body you can POST to /matches after checking it. */
    public record ScreenshotResultDto(AssetController.AssetDto asset, String mode, String readerStatus, IngestMatchCommand draft) {}

    private final AssetService assets;
    private final ScreenshotProperties props;
    private final Map<String, ScreenshotReader> readers;
    private final NamedParameterJdbcTemplate jdbc;
    private final AuditLog audit;

    public ScreenshotController(AssetService assets, ScreenshotProperties props, List<ScreenshotReader> readers,
                                NamedParameterJdbcTemplate jdbc, AuditLog audit) {
        this.assets = assets; this.props = props; this.jdbc = jdbc; this.audit = audit;
        this.readers = readers.stream().collect(java.util.stream.Collectors.toMap(ScreenshotReader::code, r -> r));
    }

    /** Store a screenshot; in READ_AND_STORE mode also return a draft read from it. Attach it with imageAssetId when posting the match. */
    @PostMapping(path = "/screenshot", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ScreenshotResultDto screenshot(@RequestParam("file") MultipartFile file) throws IOException {
        byte[] bytes = file.getBytes();
        Asset asset = assets.upload(bytes, file.getOriginalFilename(), file.getContentType());
        var dto = dto(asset);
        if (!props.mode().equals("READ_AND_STORE")) return new ScreenshotResultDto(dto, props.mode(), "STORED_ONLY", null);
        ScreenshotReader reader = readers.get(props.reader());
        if (reader == null || reader.code().equals("NONE")) return new ScreenshotResultDto(dto, props.mode(), "NOT_CONFIGURED", null);
        var draft = reader.read(bytes, file.getContentType());
        return new ScreenshotResultDto(dto, props.mode(), draft.isPresent() ? "DRAFT" : "NOTHING_READ", draft.orElse(null));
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
