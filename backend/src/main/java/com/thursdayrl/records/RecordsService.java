package com.thursdayrl.records;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

/** Records: computed holders when the data allows it, hand-entered claims always. */
@Service
public class RecordsService {

    public record HolderDto(Long playerId, String player, Long matchId, BigDecimal value, LocalDate achievedOn) {}
    public record ClaimDto(Long id, BigDecimal value, String text, String holder, Long playerId, LocalDate achievedOn, String notes) {}
    public record RecordDto(String code, String name, String description, String unit, String source,
                            List<String> aliases, List<HolderDto> computed, List<ClaimDto> claims) {}

    private final NamedParameterJdbcTemplate jdbc;

    private final com.thursdayrl.audit.AuditLog audit;

    public RecordsService(NamedParameterJdbcTemplate jdbc, com.thursdayrl.audit.AuditLog audit) { this.jdbc = jdbc; this.audit = audit; }

    public List<RecordDto> all(String source) {
        Map<String, List<HolderDto>> computed = new LinkedHashMap<>();
        jdbc.query("""
                SELECT c.record_code, c.player_id, p.name, c.match_id, c.value, c.achieved_on
                FROM v_record_current c LEFT JOIN players p ON p.id = c.player_id
                ORDER BY c.record_code, p.name""", Map.of(), rs -> {
            computed.computeIfAbsent(rs.getString(1), k -> new ArrayList<>()).add(new HolderDto(
                    (Long) rs.getObject(2), rs.getString(3), (Long) rs.getObject(4), rs.getBigDecimal(5),
                    rs.getObject(6, LocalDate.class)));
        });
        Map<String, List<ClaimDto>> claims = new LinkedHashMap<>();
        jdbc.query("SELECT record_code, id, value_numeric, value_text, holder_text, player_id, achieved_on, notes "
                + "FROM record_entries ORDER BY record_code, created_at, id", Map.of(), rs -> {
            claims.computeIfAbsent(rs.getString(1), k -> new ArrayList<>()).add(new ClaimDto(
                    rs.getLong(2), rs.getBigDecimal(3), rs.getString(4), rs.getString(5), (Long) rs.getObject(6),
                    rs.getObject(7, LocalDate.class), rs.getString(8)));
        });
        Map<String, List<String>> aliases = new LinkedHashMap<>();
        jdbc.query("SELECT record_code, alias FROM record_aliases ORDER BY alias", Map.of(), rs -> {
            aliases.computeIfAbsent(rs.getString(1), k -> new ArrayList<>()).add(rs.getString(2));
        });
        return jdbc.query("SELECT code, name, description, unit, source FROM record_definitions "
                        + "WHERE (CAST(:s AS VARCHAR) IS NULL OR source = CAST(:s AS VARCHAR)) ORDER BY sort_order",
                new MapSqlParameterSource("s", source),
                (rs, i) -> new RecordDto(rs.getString(1), rs.getString(2), rs.getString(3), rs.getString(4),
                        rs.getString(5), aliases.getOrDefault(rs.getString(1), List.of()), computed.getOrDefault(rs.getString(1), List.of()),
                        claims.getOrDefault(rs.getString(1), List.of())));
    }

    public void addClaim(String codeOrAlias, BigDecimal value, String text, String holder, Long playerId,
                         LocalDate achievedOn, String notes) {
        // the code, or one of its other names (e.g. Caliente for Señor de las roscas)
        List<String> found = jdbc.queryForList("""
                SELECT code FROM record_definitions WHERE upper(code) = upper(:c)
                UNION SELECT record_code FROM record_aliases WHERE lower(alias) = lower(:c)""",
                Map.of("c", codeOrAlias), String.class);
        if (found.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "record " + codeOrAlias);
        String code = found.get(0);
        if (value == null && (text == null || text.isBlank()))
            throw new IllegalArgumentException("value or text is required");
        audit.track("record_entries", List.of("id"), "record_code = :c", Map.of("c", code), () ->
        jdbc.update("""
                INSERT INTO record_entries (record_code, value_numeric, value_text, holder_text, player_id, achieved_on, notes)
                VALUES (:c, :v, :t, :h, :p, :d, :n)""",
                new MapSqlParameterSource("c", code).addValue("v", value).addValue("t", text).addValue("h", holder)
                        .addValue("p", playerId).addValue("d", achievedOn).addValue("n", notes)));
    }
}
