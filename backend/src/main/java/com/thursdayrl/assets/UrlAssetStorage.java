package com.thursdayrl.assets;

import java.io.IOException;
import java.io.InputStream;
import java.net.URI;
import org.springframework.stereotype.Component;

/** Read-only: the key IS the link (Google Drive share link, CDN, any website). */
@Component
public class UrlAssetStorage implements AssetStorage {
    @Override public String provider() { return "URL"; }
    @Override public boolean writable() { return false; }

    @Override
    public String store(InputStream data, String suggestedName) {
        throw new UnsupportedOperationException("URL provider is read-only");
    }

    /** Works for direct-download links. Drive "view" links return an HTML page, use a direct link when migrating. */
    @Override
    public InputStream open(String key) throws IOException { return URI.create(key).toURL().openStream(); }

    @Override public String publicUrl(String key) { return key; }
    @Override public void delete(String key) { /* nothing owned here */ }
}
