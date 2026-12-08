package com.thursdayrl.stats;

import java.time.LocalDate;
import java.util.regex.Pattern;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;

/**
 * Filters shared by the leaderboards: dates, game mode (2V2, 3V3, 4V4), championship (final) matches only,
 * team colour (BLUE / ORANGE), quarter of the year (1-4) and "the last N sessions" (nights with matches).
 * {@link #conditions} is plain SQL over the aliases v (per-match view) and gm (game_modes).
 */
public record StatsFilter(LocalDate from, LocalDate to, String mode, boolean finalsOnly, String side,
                          Integer quarter, Integer lastSessions) {

    private static final Pattern MODE = Pattern.compile("[1-9]V[1-9]|UNKNOWN");

    public static StatsFilter of(LocalDate from, LocalDate to, String mode, boolean finalsOnly, String side,
                                 Integer quarter, Integer lastSessions) {
        if (from != null && to != null && from.isAfter(to)) throw new IllegalArgumentException("from must not be after to");
        String m = mode == null || mode.isBlank() ? null : mode.trim().toUpperCase();
        if (m != null && !MODE.matcher(m).matches()) throw new IllegalArgumentException("mode must look like 2V2, 3V3 or 4V4");
        String s = side == null || side.isBlank() ? null : side.trim().toUpperCase();
        if (s != null && !s.equals("BLUE") && !s.equals("ORANGE")) throw new IllegalArgumentException("side must be BLUE or ORANGE");
        if (quarter != null && (quarter < 1 || quarter > 4)) throw new IllegalArgumentException("quarter must be 1 to 4");
        if (lastSessions != null && lastSessions < 1) throw new IllegalArgumentException("lastSessions must be at least 1");
        return new StatsFilter(from, to, m, finalsOnly, s, quarter, lastSessions);
    }

    public static StatsFilter dates(LocalDate from, LocalDate to) { return of(from, to, null, false, null, null, null); }

    public boolean isEmpty() { return mode == null && !finalsOnly && side == null && quarter == null && lastSessions == null
            && from == null && to == null; }

    /** Appended after a WHERE (starts with AND). */
    public static final String CONDITIONS = """

              AND (CAST(:from AS date) IS NULL OR v.played_on >= CAST(:from AS date))
              AND (CAST(:to   AS date) IS NULL OR v.played_on <= CAST(:to   AS date))
              AND (CAST(:mode AS VARCHAR) IS NULL OR gm.code = CAST(:mode AS VARCHAR))
              AND (NOT :finalsOnly OR v.is_final)
              AND (CAST(:side AS VARCHAR) IS NULL OR v.side = CAST(:side AS VARCHAR))
              AND (CAST(:quarter AS INTEGER) IS NULL OR EXTRACT(QUARTER FROM v.played_on) = CAST(:quarter AS INTEGER))
              AND (CAST(:lastSessions AS INTEGER) IS NULL OR v.played_on IN
                   (SELECT DISTINCT d.played_on FROM v_match_results d ORDER BY d.played_on DESC LIMIT CAST(:lastSessions AS INTEGER)))""";

    /** Same filters for rows without a game mode or side (championships). */
    public static final String CHAMPIONSHIP_CONDITIONS = """

              AND (CAST(:from AS date) IS NULL OR c.won_on >= CAST(:from AS date))
              AND (CAST(:to   AS date) IS NULL OR c.won_on <= CAST(:to   AS date))
              AND (CAST(:quarter AS INTEGER) IS NULL OR EXTRACT(QUARTER FROM c.won_on) = CAST(:quarter AS INTEGER))
              AND (CAST(:lastSessions AS INTEGER) IS NULL OR c.won_on IN
                   (SELECT DISTINCT d.played_on FROM v_match_results d ORDER BY d.played_on DESC LIMIT CAST(:lastSessions AS INTEGER)))""";

    public MapSqlParameterSource params() {
        return new MapSqlParameterSource().addValue("from", from).addValue("to", to).addValue("mode", mode)
                .addValue("finalsOnly", finalsOnly).addValue("side", side).addValue("quarter", quarter)
                .addValue("lastSessions", lastSessions);
    }
}
