package com.thursdayrl.assets;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.*;
import java.time.LocalDate;
import java.util.UUID;
import org.springframework.stereotype.Component;

/** Files under app.assets.local-dir. key = yyyy/MM/uuid.ext (relative, so the folder can move). */
@Component
public class LocalAssetStorage implements AssetStorage {

    private final Path root;

    public LocalAssetStorage(AssetProperties props) {
        this.root = Path.of(props.localDir()).toAbsolutePath().normalize();
    }

    @Override public String provider() { return "LOCAL"; }
    @Override public boolean writable() { return true; }

    @Override
    public String store(InputStream data, String suggestedName) throws IOException {
        LocalDate d = LocalDate.now();
        String key = "%d/%02d/%s%s".formatted(d.getYear(), d.getMonthValue(), UUID.randomUUID(), extension(suggestedName));
        Path target = resolve(key);
        Files.createDirectories(target.getParent());
        Files.copy(data, target, StandardCopyOption.REPLACE_EXISTING);
        return key;
    }

    @Override public InputStream open(String key) throws IOException { return Files.newInputStream(resolve(key)); }

    /** streamed by the API, no direct link */
    @Override public String publicUrl(String key) { return null; }

    @Override public void delete(String key) throws IOException { Files.deleteIfExists(resolve(key)); }

    private Path resolve(String key) {
        // legacy keys look like "/uploads/match_x.jpg": treat them as relative to the asset directory, never as absolute paths
        Path p = root.resolve(key.replaceFirst("^/+", "")).normalize();
        if (!p.startsWith(root)) throw new IllegalArgumentException("Path escapes asset directory: " + key);
        return p;
    }

    private static String extension(String name) {
        if (name == null) return "";
        int dot = name.lastIndexOf('.');
        String ext = dot < 0 ? "" : name.substring(dot).toLowerCase();
        return ext.matches("\\.[a-z0-9]{1,5}") ? ext : "";
    }
}
