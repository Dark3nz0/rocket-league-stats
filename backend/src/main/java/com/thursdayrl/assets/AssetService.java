package com.thursdayrl.assets;

import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.security.MessageDigest;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** The only place that knows which backend holds which asset. Everything else uses asset ids. */
@Service
public class AssetService {

    private final AssetRepository assets;
    private final AssetProperties props;
    private final Map<String, AssetStorage> storages;

    public AssetService(AssetRepository assets, AssetProperties props, List<AssetStorage> storages) {
        this.assets = assets; this.props = props;
        this.storages = storages.stream().collect(Collectors.toMap(AssetStorage::provider, Function.identity()));
    }

    public AssetStorage storage(String provider) {
        AssetStorage s = storages.get(provider);
        if (s == null) throw new IllegalStateException("Storage provider not configured: " + provider);
        return s;
    }

    /** Upload to the current default provider. */
    @Transactional
    public Asset upload(byte[] bytes, String originalName, String contentType) throws IOException {
        checkUpload(bytes, contentType);
        AssetStorage target = storage(props.defaultProvider());
        if (!target.writable()) throw new IllegalStateException("Default provider is read-only: " + target.provider());
        String key = target.store(new ByteArrayInputStream(bytes), originalName);
        return assets.save(new Asset(target.provider(), key, contentType, (long) bytes.length, sha256(bytes)));
    }

    /** Size, declared type and (for png/jpeg/webp) the real file signature must match the configured limits. */
    void checkUpload(byte[] bytes, String contentType) {
        if (bytes == null || bytes.length == 0) throw new IllegalArgumentException("The file is empty");
        if (bytes.length > props.maxSizeBytes()) {
            throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.PAYLOAD_TOO_LARGE,
                    "The file is larger than " + props.maxSizeBytes() / (1024 * 1024) + " MB");
        }
        String type = contentType == null ? "" : contentType.toLowerCase();
        if (!props.allowedTypes().contains(type)) {
            throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.UNSUPPORTED_MEDIA_TYPE,
                    "Allowed types: " + String.join(", ", props.allowedTypes()));
        }
        if (!FileSignature.matches(type, bytes)) {
            throw new IllegalArgumentException("The file content is not a " + type);
        }
    }

    /** Register a link that lives elsewhere (Google Drive, CDN...). Same link twice returns the same asset. */
    @Transactional
    public Asset registerExternalUrl(String url) {
        String clean = DriveLinks.direct(url.trim());
        return assets.findByProviderCodeAndStorageKey("URL", clean)
                .orElseGet(() -> assets.save(new Asset("URL", clean, null, null, null)));
    }

    public Asset get(Long id) {
        return assets.findById(id).orElseThrow(() -> new IllegalArgumentException("asset " + id + " not found"));
    }

    /** Browser-usable link, or the streaming endpoint when the provider has no public link. Null id -> null. */
    public String urlFor(Long assetId) {
        if (assetId == null) return null;
        Asset a = get(assetId);
        String direct = storage(a.getProviderCode()).publicUrl(a.getStorageKey());
        return direct != null ? direct : "/api/v1/assets/" + a.getId() + "/content";
    }

    public InputStream open(Asset a) throws IOException {
        return storage(a.getProviderCode()).open(a.getStorageKey());
    }

    static String sha256(byte[] bytes) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(bytes));
        } catch (java.security.NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}
