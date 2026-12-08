package com.thursdayrl.assets;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * app.assets.default-provider decides where NEW uploads go (LOCAL | S3). Existing rows keep their own provider,
 * so switching the default is safe; use AssetMigrationService to move old rows.
 */
@ConfigurationProperties(prefix = "app.assets")
public record AssetProperties(String defaultProvider, String localDir, S3 s3, Long maxSizeBytes,
                              java.util.List<String> allowedTypes) {
    public AssetProperties {
        if (defaultProvider == null || defaultProvider.isBlank()) defaultProvider = "LOCAL";
        if (localDir == null || localDir.isBlank()) localDir = "./uploads";
        if (s3 == null) s3 = new S3(null, null);
        if (maxSizeBytes == null || maxSizeBytes <= 0) maxSizeBytes = 10L * 1024 * 1024;
        if (allowedTypes == null || allowedTypes.isEmpty()) allowedTypes = java.util.List.of("image/png", "image/jpeg", "image/webp");
    }

    /** baseUrl = public bucket / CDN prefix used to build links. */
    public record S3(String bucket, String baseUrl) {}
}
