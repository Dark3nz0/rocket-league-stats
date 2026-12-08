package com.thursdayrl.profile;

import com.thursdayrl.assets.AssetService;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

/** Skill grades (0..5, kept as history) and representative logos of a player. */
@Service
public class ProfileService {

    public record SkillDto(String code, String name, String description) {}
    public record RatingDto(String skill, int rating, LocalDate ratedOn) {}
    public record PlayerLogoDto(Long id, String kind, Long assetId, String url, String description,
                                LocalDate validFrom, LocalDate validTo, boolean datesEstimated) {}

    private final NamedParameterJdbcTemplate jdbc;
    private final AssetService assets;
    private final com.thursdayrl.audit.AuditLog audit;

    public ProfileService(NamedParameterJdbcTemplate jdbc, AssetService assets, com.thursdayrl.audit.AuditLog audit) {
        this.jdbc = jdbc; this.assets = assets; this.audit = audit;
    }

    public List<SkillDto> skills() {
        return jdbc.query("SELECT code, name, description FROM skills ORDER BY sort_order", Map.of(),
                (rs, i) -> new SkillDto(rs.getString(1), rs.getString(2), rs.getString(3)));
    }

    private void requirePlayer(long id) {
        Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM players WHERE id = :id", Map.of("id", id), Integer.class);
        if (n == null || n == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "player " + id);
    }

    /** current = latest grade per skill; history = every grade ever given. */
    public List<RatingDto> ratings(long playerId, boolean history) {
        requirePlayer(playerId);
        String sql = history
                ? "SELECT r.skill_code, r.rating, r.rated_on FROM player_skill_ratings r JOIN skills s ON s.code = r.skill_code "
                  + "WHERE r.player_id = :p ORDER BY r.rated_on DESC, s.sort_order"
                : "SELECT c.skill_code, c.rating, c.rated_on FROM v_player_skills_current c JOIN skills s ON s.code = c.skill_code "
                  + "WHERE c.player_id = :p ORDER BY s.sort_order";
        return jdbc.query(sql, Map.of("p", playerId),
                (rs, i) -> new RatingDto(rs.getString(1), rs.getInt(2), rs.getObject(3, LocalDate.class)));
    }

    /** Grades the given skills on one date; grading the same skill on the same date again replaces it. */
    @Transactional
    public void rate(long playerId, LocalDate ratedOn, Map<String, Integer> ratings) {
        requirePlayer(playerId);
        for (var e : ratings.entrySet()) {
            Integer exists = jdbc.queryForObject("SELECT COUNT(*) FROM skills WHERE code = :c",
                    Map.of("c", e.getKey()), Integer.class);
            if (exists == null || exists == 0) throw new IllegalArgumentException("unknown skill " + e.getKey());
            if (e.getValue() == null || e.getValue() < 0 || e.getValue() > 5)
                throw new IllegalArgumentException("rating for " + e.getKey() + " must be 0..5");
            audit.track("player_skill_ratings", List.of("player_id", "skill_code", "rated_on"),
                    "player_id = :p AND skill_code = :s AND rated_on = :d",
                    Map.of("p", playerId, "s", e.getKey(), "d", ratedOn), () ->
            jdbc.update("""
                    INSERT INTO player_skill_ratings (player_id, skill_code, rating, rated_on)
                    VALUES (:p, :s, :r, :d)
                    ON CONFLICT (player_id, skill_code, rated_on) DO UPDATE SET rating = EXCLUDED.rating""",
                    new MapSqlParameterSource("p", playerId).addValue("s", e.getKey())
                            .addValue("r", e.getValue()).addValue("d", ratedOn)));
        }
    }

    public List<PlayerLogoDto> logos(long playerId) {
        requirePlayer(playerId);
        return jdbc.query("SELECT id, kind_code, asset_id, description, valid_from, valid_to, dates_estimated FROM player_logos "
                        + "WHERE player_id = :p ORDER BY valid_from NULLS FIRST, id", Map.of("p", playerId),
                (rs, i) -> new PlayerLogoDto(rs.getLong(1), rs.getString(2), rs.getLong(3), assets.urlFor(rs.getLong(3)),
                        rs.getString(4), rs.getObject(5, LocalDate.class), rs.getObject(6, LocalDate.class), rs.getBoolean(7)));
    }

    /** Replaces the validity dates of one logo (a real date clears the estimate flag). */
    @Transactional
    public void setLogoDates(long playerId, long logoId, LocalDate from, LocalDate to, boolean estimated) {
        requirePlayer(playerId);
        int n = audit.track("player_logos", List.of("id"), "id = :id", Map.of("id", logoId), () -> jdbc.update("UPDATE player_logos SET valid_from = :f, valid_to = :t, dates_estimated = :e WHERE id = :id AND player_id = :p",
                new MapSqlParameterSource("f", from).addValue("t", to).addValue("e", estimated).addValue("id", logoId).addValue("p", playerId)));
        if (n == 0) throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.NOT_FOUND, "logo " + logoId + " of player " + playerId);
    }

    /** New logo from validFrom on; the logo of the same kind that was open is closed that day. */
    @Transactional
    public void addLogo(long playerId, String kind, Long assetId, String imageUrl, String description, LocalDate validFrom) {
        requirePlayer(playerId);
        long asset = assetId != null ? assets.get(assetId).getId() : assets.registerExternalUrl(imageUrl).getId();
        audit.track("player_logos", List.of("id"), "player_id = :p", Map.of("p", playerId), () -> {
            jdbc.update("UPDATE player_logos SET valid_to = :d WHERE player_id = :p AND kind_code = :k "
                            + "AND valid_to IS NULL AND (valid_from IS NULL OR valid_from < :d)",
                    new MapSqlParameterSource("d", validFrom).addValue("p", playerId).addValue("k", kind));
            jdbc.update("INSERT INTO player_logos (player_id, kind_code, asset_id, description, valid_from) "
                            + "VALUES (:p, :k, :a, :de, :d)",
                    new MapSqlParameterSource("p", playerId).addValue("k", kind).addValue("a", asset)
                            .addValue("de", description).addValue("d", validFrom));
        });
    }
}
