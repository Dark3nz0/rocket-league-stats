package com.thursdayrl.api;

import com.thursdayrl.assets.AssetService;
import com.thursdayrl.audit.AuditLog;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.web.bind.annotation.*;

/** Assets nothing points to (an uploaded screenshot that was never attached). Report first, delete only on request. */
@RestController
@RequestMapping("/api/v1/admin/assets/orphans")
public class AssetCleanupController {

    public record OrphanDto(long id, String provider, String key, OffsetDateTime createdAt) {}
    public record CleanupResult(int found, int deleted, List<OrphanDto> orphans) {}

    private static final String ORPHANS = """
        SELECT a.id, a.provider_code, a.storage_key, a.created_at FROM assets a
        WHERE a.created_at < NOW() - make_interval(hours => :hours)
          AND NOT EXISTS (SELECT 1 FROM matches m WHERE m.image_asset_id = a.id)
          AND NOT EXISTS (SELECT 1 FROM team_logos t WHERE t.asset_id = a.id)
          AND NOT EXISTS (SELECT 1 FROM player_logos p WHERE p.asset_id = a.id)
          AND NOT EXISTS (SELECT 1 FROM tournaments t WHERE t.logo_asset_id = a.id)
          AND NOT EXISTS (SELECT 1 FROM pending_match_uploads u WHERE u.image_asset_id = a.id)
        ORDER BY a.id""";

    private final NamedParameterJdbcTemplate jdbc;
    private final AssetService assets;
    private final AuditLog audit;

    public AssetCleanupController(NamedParameterJdbcTemplate jdbc, AssetService assets, AuditLog audit) {
        this.jdbc = jdbc; this.assets = assets; this.audit = audit;
    }

    /** Lists them. olderThanHours (default 24) leaves recent uploads alone while someone is still filling the form. */
    @GetMapping
    public CleanupResult list(@RequestParam(defaultValue = "24") int olderThanHours) { return run(olderThanHours, false); }

    /** Deletes them (file and row). Only with confirm=true; without it this is the same as the list. */
    @DeleteMapping
    public CleanupResult delete(@RequestParam(defaultValue = "24") int olderThanHours,
                                @RequestParam(defaultValue = "false") boolean confirm) {
        return run(olderThanHours, confirm);
    }

    private CleanupResult run(int hours, boolean delete) {
        List<OrphanDto> found = jdbc.query(ORPHANS, Map.of("hours", Math.max(hours, 0)), (rs, i) ->
                new OrphanDto(rs.getLong(1), rs.getString(2), rs.getString(3), rs.getObject(4, OffsetDateTime.class)));
        int deleted = 0;
        if (delete) {
            for (OrphanDto o : found) {
                try { assets.storage(o.provider()).delete(o.key()); } catch (java.io.IOException e) { continue; }
                audit.track("assets", List.of("id"), "id = :id", Map.of("id", o.id()), () ->
                        jdbc.update("DELETE FROM assets WHERE id = :id", Map.of("id", o.id())));
                deleted++;
            }
        }
        return new CleanupResult(found.size(), deleted, found);
    }
}
