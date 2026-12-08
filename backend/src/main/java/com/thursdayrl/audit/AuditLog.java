package com.thursdayrl.audit;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.*;
import java.util.function.Supplier;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Component;

/**
 * Row-level change history written by the application (ADR 0003: no triggers).
 * Same shape the old audit trigger wrote: table, row key, action, actor, old and new row as JSON.
 */
@Component
public class AuditLog {
    private final NamedParameterJdbcTemplate jdbc;
    private final ObjectMapper json;

    public AuditLog(NamedParameterJdbcTemplate jdbc, ObjectMapper json) {
        this.jdbc = jdbc; this.json = json;
    }

    /** Rows of {@code table} matching {@code where}, keyed by the joined primary-key values. */
    public Map<String, Map<String, Object>> rows(String table, List<String> pk, String where, Map<String, ?> params) {
        Map<String, Map<String, Object>> out = new LinkedHashMap<>();
        jdbc.query("SELECT * FROM " + table + " WHERE " + where, new MapSqlParameterSource(new HashMap<>(params)), rs -> {
            Map<String, Object> row = new LinkedHashMap<>();
            var md = rs.getMetaData();
            for (int i = 1; i <= md.getColumnCount(); i++) row.put(md.getColumnLabel(i), rs.getObject(i));
            out.put(keyOf(pk, row), row);
        });
        return out;
    }

    /** Runs {@code op}, then logs INSERT/UPDATE/DELETE for every row of the scope that changed. */
    public <T> T track(String table, List<String> pk, String where, Map<String, ?> params, Supplier<T> op) {
        var before = rows(table, pk, where, params);
        T result = op.get();
        diff(table, before, rows(table, pk, where, params));
        return result;
    }

    public void track(String table, List<String> pk, String where, Map<String, ?> params, Runnable op) {
        track(table, pk, where, params, () -> { op.run(); return null; });
    }

    public void diff(String table, Map<String, Map<String, Object>> before, Map<String, Map<String, Object>> after) {
        after.forEach((k, row) -> {
            var old = before.get(k);
            if (old == null) log(table, k, "INSERT", null, row);
            else if (!old.equals(row)) log(table, k, "UPDATE", old, row);
        });
        before.forEach((k, row) -> { if (!after.containsKey(k)) log(table, k, "DELETE", row, null); });
    }

    public void log(String table, String rowPk, String action, Map<String, Object> oldData, Map<String, Object> newData) {
        jdbc.update("""
            INSERT INTO audit_log (table_name, row_pk, action, changed_by, changed_from, old_data, new_data)
            VALUES (:t, :k, :a, :by, :from, CAST(:o AS jsonb), CAST(:n AS jsonb))""",
            new MapSqlParameterSource().addValue("t", table).addValue("k", rowPk).addValue("a", action)
                .addValue("by", Actor.get()).addValue("from", Actor.origin()).addValue("o", write(oldData)).addValue("n", write(newData)));
    }

    private String write(Map<String, Object> m) {
        if (m == null) return null;
        try { return json.writeValueAsString(m); }
        catch (JsonProcessingException e) { throw new IllegalStateException("audit serialization failed", e); }
    }

    private static String keyOf(List<String> pk, Map<String, Object> row) {
        StringBuilder sb = new StringBuilder();
        for (String c : pk) sb.append(sb.length() > 0 ? "," : "").append(row.get(c));
        return sb.toString();
    }
}
