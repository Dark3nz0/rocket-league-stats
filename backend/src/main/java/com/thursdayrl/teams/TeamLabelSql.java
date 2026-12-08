package com.thursdayrl.teams;

/**
 * Plain-SQL expression for a team's display name on a date (ADR 0003: no DB functions).
 * Name valid on the date, else the latest name, else the roster label of its latest match.
 */
public final class TeamLabelSql {
    private TeamLabelSql() {}

    public static String of(String teamId, String date) {
        return """
            CAST(COALESCE((SELECT n.name FROM team_names n WHERE n.team_id = %1$s
                ORDER BY CASE WHEN COALESCE(n.valid_from, DATE '0001-01-01') <= %2$s
                               AND COALESCE(n.valid_to, DATE '9999-12-31') > %2$s THEN 0 ELSE 1 END,
                         CASE WHEN n.valid_from IS NULL THEN 0 ELSE 1 END, n.valid_from DESC
                LIMIT 1),
               (SELECT l.label FROM v_team_roster_label l WHERE l.team_id = %1$s)) AS VARCHAR)"""
            .formatted(teamId, date);
    }
}
