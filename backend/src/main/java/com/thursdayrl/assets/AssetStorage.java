package com.thursdayrl.assets;

import java.io.IOException;
import java.io.InputStream;

/** One implementation per storage backend. Add a new class + a row in storage_providers to support another. */
public interface AssetStorage {
    /** matches storage_providers.code */
    String provider();

    /** false for read-only providers (external links). */
    boolean writable();

    /** Stores the bytes and returns the storage key to save in assets.storage_key. */
    String store(InputStream data, String suggestedName) throws IOException;

    InputStream open(String key) throws IOException;

    /** Link a browser can use. Providers that cannot expose one return null (app then streams via /assets/{id}/content). */
    String publicUrl(String key);

    void delete(String key) throws IOException;
}
