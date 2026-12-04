package com.thursdayrl.assets;

import java.io.InputStream;
import java.util.ArrayList;
import java.util.List;
import org.springframework.stereotype.Service;

/**
 * Moves assets from one provider to another (LOCAL -> S3, URL -> LOCAL, ...).
 * Copies the bytes, then repoints the assets row. Source files are NOT deleted, so a failed or
 * wrong run is reversible. Each asset is its own transaction, so a re-run continues where it stopped.
 */
@Service
public class AssetMigrationService {

    public record Report(int found, int moved, List<String> failures) {}

    private final AssetRepository assets;
    private final AssetService service;

    public AssetMigrationService(AssetRepository assets, AssetService service) {
        this.assets = assets; this.service = service;
    }

    public Report migrate(String from, String to, boolean dryRun) {
        AssetStorage source = service.storage(from);
        AssetStorage target = service.storage(to);
        if (from.equals(to)) throw new IllegalArgumentException("from and to are the same provider");
        if (!target.writable()) throw new IllegalArgumentException("Target provider is read-only: " + to);

        List<Asset> toMove = assets.findByProviderCode(from);
        int moved = 0;
        List<String> failures = new ArrayList<>();
        for (Asset a : toMove) {
            if (dryRun) continue;
            try (InputStream in = source.open(a.getStorageKey())) {
                String newKey = target.store(in, a.getStorageKey());
                a.moveTo(to, newKey);
                assets.save(a);
                moved++;
            } catch (Exception e) {
                failures.add("asset " + a.getId() + " (" + a.getStorageKey() + "): " + e.getMessage());
            }
        }
        return new Report(toMove.size(), moved, failures);
    }
}
