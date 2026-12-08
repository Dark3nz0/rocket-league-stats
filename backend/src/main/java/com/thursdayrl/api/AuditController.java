package com.thursdayrl.api;

import java.time.OffsetDateTime;
import java.util.List;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** Change history written by the application (ADR 0003). ADMIN only when auth is on. */
@RestController
@RequestMapping("/api/v1/admin/audit")
public class AuditController {

    /** oldData / newData are the row as JSON text; null for INSERT / DELETE respectively. */
    public record AuditEntryDto(long id, String table, String rowPk, String action, OffsetDateTime changedAt,
                                String changedBy, String changedFrom, String oldData, String newData) {}

    private final NamedParameterJdbcTemplate jdbc;

    public AuditController(NamedParameterJdbcTemplate jdbc) { this.jdbc = jdbc; }

    /** Oldest first. All filters optional; limit defaults to 200 (max 1000). */
    @GetMapping
    public List<AuditEntryDto> history(@RequestParam(required = false) String table,
                                       @RequestParam(required = false) String rowPk,
                                       @RequestParam(required = false) String changedBy,
                                       @RequestParam(defaultValue = "200") int limit) {
        int cap = Math.max(1, Math.min(limit, 1000));
        return jdbc.query("""
            SELECT id, table_name, row_pk, action, changed_at, changed_by, changed_from,
                   CAST(old_data AS VARCHAR) AS old_data, CAST(new_data AS VARCHAR) AS new_data
            FROM audit_log
            WHERE (CAST(:t AS VARCHAR) IS NULL OR table_name = :t)
              AND (CAST(:k AS VARCHAR) IS NULL OR row_pk = :k)
              AND (CAST(:by AS VARCHAR) IS NULL OR changed_by = :by)
            ORDER BY id DESC LIMIT :n""",
            new MapSqlParameterSource("t", table).addValue("k", rowPk).addValue("by", changedBy).addValue("n", cap),
            (rs, i) -> new AuditEntryDto(rs.getLong("id"), rs.getString("table_name"), rs.getString("row_pk"),
                rs.getString("action"), rs.getObject("changed_at", OffsetDateTime.class), rs.getString("changed_by"),
                rs.getString("changed_from"), rs.getString("old_data"), rs.getString("new_data"))).reversed();
    }
}
