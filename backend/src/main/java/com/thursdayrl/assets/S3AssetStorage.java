package com.thursdayrl.assets;

import java.io.IOException;
import java.io.InputStream;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

/**
 * Placeholder for object storage (S3 / MinIO / R2). Only registered when app.assets.s3.bucket is set.
 * TODO (task AS-3): add the AWS SDK v2 dependency and implement store/open/delete.
 * Links already work for public buckets or a CDN through app.assets.s3.base-url.
 */
@Component
@ConditionalOnProperty(prefix = "app.assets.s3", name = "bucket")
public class S3AssetStorage implements AssetStorage {

    private final AssetProperties props;

    public S3AssetStorage(AssetProperties props) { this.props = props; }

    @Override public String provider() { return "S3"; }
    @Override public boolean writable() { return false; }   // flip to true when store() is implemented

    @Override public String store(InputStream data, String suggestedName) throws IOException {
        throw new UnsupportedOperationException("S3 upload not implemented yet (task AS-3)");
    }

    @Override public InputStream open(String key) throws IOException {
        throw new UnsupportedOperationException("S3 download not implemented yet (task AS-3)");
    }

    @Override public String publicUrl(String key) {
        String base = props.s3().baseUrl();
        return base == null ? null : base.replaceAll("/+$", "") + "/" + key;
    }

    @Override public void delete(String key) throws IOException {
        throw new UnsupportedOperationException("S3 delete not implemented yet (task AS-3)");
    }
}
