package com.thursdayrl.api;

import com.thursdayrl.audit.AuditLog;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

/** Player profile, rename and merge. All writes are audited; aliases make old names keep resolving. */
@Service
public class PlayerService {

    public record ProfileDto(long id, String name, boolean active, boolean bot, List<String> aliases,
                             int matches, LocalDate firstPlayedOn, LocalDate lastPlayedOn) {}
    public record HistoryDto(long matchId, LocalDate playedOn, String side, String result, int teamGoals, int opponentGoals,
                             int points, int goals, int assists, int saves, int shots, boolean mvp, boolean finalMatch) {}

    private static final List<String> ID = List.of("id");
    private final NamedParameterJdbcTemplate jdbc;
    private final AuditLog audit;

    public PlayerService(NamedParameterJdbcTemplate jdbc, AuditLog audit) { this.jdbc = jdbc; this.audit = audit; }

    public ProfileDto profile(long id) {
        var p = jdbc.query("SELECT name, is_active, is_bot FROM players WHERE id = :id", Map.of("id", id),
                rs -> rs.next() ? new Object[] {rs.getString(1), rs.getBoolean(2), rs.getBoolean(3)} : null);
        if (p == null) throw notFound(id);
        List<String> aliases = jdbc.queryForList("SELECT alias FROM player_aliases WHERE player_id = :id ORDER BY alias",
                Map.of("id", id), String.class);
        var t = jdbc.queryForMap("SELECT COUNT(*) AS n, MIN(played_on) AS first_on, MAX(played_on) AS last_on "
                + "FROM v_player_match_results WHERE player_id = :id", Map.of("id", id));
        return new ProfileDto(id, (String) p[0], (Boolean) p[1], (Boolean) p[2], aliases, ((Number) t.get("n")).intValue(),
                t.get("first_on") == null ? null : ((java.sql.Date) t.get("first_on")).toLocalDate(),
                t.get("last_on") == null ? null : ((java.sql.Date) t.get("last_on")).toLocalDate());
    }

    public List<HistoryDto> history(long id, int page, int size) {
        profile(id);
        if (page < 0 || size < 1) throw new IllegalArgumentException("page must be 0 or more and size at least 1");
        int cap = Math.min(size, 100);
        return jdbc.query("""
            SELECT match_id, played_on, side, result, team_goals, opponent_goals, points, goals, assists, saves, shots, mvp, is_final
            FROM v_player_match_results WHERE player_id = :id ORDER BY played_on DESC, match_id DESC
            LIMIT :n OFFSET :o""", new MapSqlParameterSource("id", id).addValue("n", cap).addValue("o", (long) Math.max(page, 0) * cap),
                (rs, i) -> new HistoryDto(rs.getLong(1), rs.getObject(2, LocalDate.class), rs.getString(3), rs.getString(4),
                        rs.getInt(5), rs.getInt(6), rs.getInt(7), rs.getInt(8), rs.getInt(9), rs.getInt(10), rs.getInt(11),
                        rs.getBoolean(12), rs.getBoolean(13)));
    }

    /** Rename and/or (de)activate. The old name stays as an alias so it still resolves. */
    @Transactional
    public ProfileDto update(long id, String newName, Boolean active) {
        var current = profile(id);
        String name = newName == null ? current.name() : newName.trim().replaceAll("\\s+", " ");
        if (name.isBlank()) throw new IllegalArgumentException("name must not be blank");
        if (!name.equalsIgnoreCase(current.name())) {
            ensureFree(name, id);
            audit.track("players", ID, "id = :id", Map.of("id", id), () ->
                    jdbc.update("UPDATE players SET name = :n WHERE id = :id", Map.of("n", name, "id", id)));
            addAlias(id, current.name());
            removeAlias(id, name);
        }
        if (active != null && active != current.active()) {
            audit.track("players", ID, "id = :id", Map.of("id", id), () ->
                    jdbc.update("UPDATE players SET is_active = :a WHERE id = :id", Map.of("a", active, "id", id)));
        }
        return profile(id);
    }

    /** Moves everything of {@code sourceId} to {@code targetId} and removes the source; its name becomes an alias. */
    @Transactional
    public ProfileDto merge(long sourceId, long targetId) {
        if (sourceId == targetId) throw new IllegalArgumentException("a player cannot be merged into itself");
        var source = profile(sourceId);
        var target = profile(targetId);
        if (source.bot() != target.bot()) throw new IllegalArgumentException("a bot and a human cannot be merged");
        Integer clash = jdbc.queryForObject("""
            SELECT COUNT(*) FROM match_player_stats a JOIN match_player_stats b
              ON a.match_id = b.match_id AND a.side = b.side AND a.player_id = :s AND b.player_id = :t""",
                Map.of("s", sourceId, "t", targetId), Integer.class);
        if (clash != null && clash > 0) {
            throw new ResponseStatusException(HttpStatus.CONFLICT,
                    "Both players are in the same match on the same side (" + clash + " matches); fix those matches first");
        }
        Map<String, Object> p = Map.of("s", sourceId, "t", targetId);
        String both = "player_id IN (:s, :t)";
        move("match_player_stats", List.of("match_id", "player_id", "side"), both, p, null);
        move("championship_roster", List.of("championship_id", "player_id"), both, p,
                "DELETE FROM championship_roster WHERE player_id = :s AND championship_id IN "
                        + "(SELECT championship_id FROM championship_roster WHERE player_id = :t)");
        move("team_members", List.of("team_id", "player_id"), both, p,
                "DELETE FROM team_members WHERE player_id = :s AND team_id IN (SELECT team_id FROM team_members WHERE player_id = :t)");
        move("player_skill_ratings", ID, both, p,
                "DELETE FROM player_skill_ratings WHERE player_id = :s AND (skill_code, rated_on) IN "
                        + "(SELECT skill_code, rated_on FROM player_skill_ratings WHERE player_id = :t)");
        move("player_logos", ID, both, p, null);
        move("tournament_placements", ID, both, p,
                "DELETE FROM tournament_placements WHERE player_id = :s AND (tournament_id, place) IN "
                        + "(SELECT tournament_id, place FROM tournament_placements WHERE player_id = :t)");
        audit.track("record_entries", ID, "player_id IN (:s, :t)", p, () ->
                jdbc.update("UPDATE record_entries SET player_id = :t WHERE player_id = :s", p));
        jdbc.update("UPDATE app_users SET player_id = :t WHERE player_id = :s "
                + "AND NOT EXISTS (SELECT 1 FROM app_users WHERE player_id = :t)", p);
        jdbc.update("UPDATE app_users SET player_id = NULL WHERE player_id = :s", p);
        // names: the source's own aliases and its name now point to the target
        List<String> names = new java.util.ArrayList<>(source.aliases());
        names.add(source.name());
        jdbc.update("DELETE FROM player_aliases WHERE player_id = :s", p);
        audit.track("players", ID, "id IN (:s, :t)", p, () -> jdbc.update("DELETE FROM players WHERE id = :s", p));
        for (String n : names) addAlias(targetId, n);
        return profile(targetId);
    }

    public List<String> aliases(long id) { return profile(id).aliases(); }

    @Transactional
    public ProfileDto addAliasFor(long id, String alias) {
        profile(id);
        String clean = alias.trim().replaceAll("\\s+", " ");
        if (clean.isBlank()) throw new IllegalArgumentException("alias must not be blank");
        ensureFree(clean, id);
        addAlias(id, clean);
        return profile(id);
    }

    @Transactional
    public void removeAliasFor(long id, String alias) {
        profile(id);
        removeAlias(id, alias);
    }

    /** Id of the player a typed name resolves to (name or alias, ignoring case), else empty. */
    public java.util.Optional<Long> resolve(String name) {
        var ids = jdbc.queryForList("""
            SELECT id FROM players WHERE lower(name) = lower(:n)
            UNION SELECT player_id FROM player_aliases WHERE lower(alias) = lower(:n)""", Map.of("n", name), Long.class);
        return ids.stream().findFirst();
    }

    private void move(String table, List<String> pk, String where, Map<String, Object> p, String dropConflicts) {
        audit.track(table, pk, where, p, () -> {
            if (dropConflicts != null) jdbc.update(dropConflicts, p);
            jdbc.update("UPDATE " + table + " SET player_id = :t WHERE player_id = :s", p);
        });
    }

    private void ensureFree(String name, long exceptPlayer) {
        resolve(name).filter(other -> other != exceptPlayer).ifPresent(other -> {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "'" + name + "' already belongs to player " + other);
        });
    }

    private void addAlias(long playerId, String alias) {
        if (resolve(alias).isPresent()) return;   // already a name or an alias of someone
        audit.track("player_aliases", ID, "player_id = :p", Map.of("p", playerId), () ->
                jdbc.update("INSERT INTO player_aliases (player_id, alias) VALUES (:p, :a)", Map.of("p", playerId, "a", alias)));
    }

    private void removeAlias(long playerId, String alias) {
        audit.track("player_aliases", ID, "player_id = :p", Map.of("p", playerId), () ->
                jdbc.update("DELETE FROM player_aliases WHERE player_id = :p AND lower(alias) = lower(:a)",
                        Map.of("p", playerId, "a", alias)));
    }

    private static ResponseStatusException notFound(long id) {
        return new ResponseStatusException(HttpStatus.NOT_FOUND, "player " + id);
    }
}
