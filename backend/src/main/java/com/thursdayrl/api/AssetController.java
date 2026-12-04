package com.thursdayrl.api;

import com.thursdayrl.assets.Asset;
import com.thursdayrl.assets.AssetMigrationService;
import com.thursdayrl.assets.AssetService;
import java.io.IOException;
import java.io.InputStream;
import java.net.URI;
import org.springframework.core.io.InputStreamResource;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

@RestController
@RequestMapping("/api/v1")
public class AssetController {

    public record AssetDto(Long id, String provider, String url, String contentType, Long sizeBytes) {}
    public record RegisterUrlRequest(String url) {}

    private final AssetService assets;
    private final AssetMigrationService migration;

    public AssetController(AssetService assets, AssetMigrationService migration) {
        this.assets = assets; this.migration = migration;
    }

    @PostMapping(path = "/assets", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public AssetDto upload(@RequestParam("file") MultipartFile file) throws IOException {
        String type = file.getContentType();
        if (type == null || !type.startsWith("image/")) throw new IllegalArgumentException("Only image uploads are accepted");
        return dto(assets.upload(file.getBytes(), file.getOriginalFilename(), type));
    }

    /** Register an image that already lives somewhere else (Google Drive link, CDN...). */
    @PostMapping("/assets/url")
    public AssetDto registerUrl(@RequestBody RegisterUrlRequest req) {
        if (req.url() == null || !req.url().matches("(?i)^https?://.+")) throw new IllegalArgumentException("url must be http(s)");
        return dto(assets.registerExternalUrl(req.url()));
    }

    @GetMapping("/assets/{id}")
    public AssetDto get(@PathVariable Long id) { return dto(assets.get(id)); }

    /** Bytes for providers without a public link (LOCAL); redirect for the rest. */
    @GetMapping("/assets/{id}/content")
    public ResponseEntity<?> content(@PathVariable Long id) throws IOException {
        Asset a = assets.get(id);
        String url = assets.urlFor(id);
        if (!url.startsWith("/api/")) {
            return ResponseEntity.status(302).location(URI.create(url)).build();
        }
        InputStream in = assets.open(a);
        MediaType type = a.getContentType() == null ? MediaType.APPLICATION_OCTET_STREAM : MediaType.parseMediaType(a.getContentType());
        return ResponseEntity.ok().contentType(type)
                .header(HttpHeaders.CACHE_CONTROL, "public, max-age=86400")
                .body(new InputStreamResource(in));
    }

    /** Admin: move every asset from one provider to another, e.g. ?from=LOCAL&to=S3&dryRun=true */
    @PostMapping("/admin/assets/migrate")
    public AssetMigrationService.Report migrate(@RequestParam String from, @RequestParam String to,
                                                @RequestParam(defaultValue = "true") boolean dryRun) {
        return migration.migrate(from.toUpperCase(), to.toUpperCase(), dryRun);
    }

    private AssetDto dto(Asset a) {
        return new AssetDto(a.getId(), a.getProviderCode(), assets.urlFor(a.getId()), a.getContentType(), a.getSizeBytes());
    }
}
