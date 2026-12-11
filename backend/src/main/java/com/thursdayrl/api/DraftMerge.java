package com.thursdayrl.api;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.function.Function;

/**
 * Computes the payload of a draft from its layers. Trust order per field: typed (person, chat command) over the final
 * scoreboard over the roster screenshot. A roster screenshot only counts for names, sides, bot flags, mode and team names:
 * its numbers are start-of-game values and are ignored. Players are matched by canonical name (aliases resolved), not by
 * position. When a person typed players, that list says who is in the match and the screenshots only add their numbers.
 */
final class DraftMerge {
    record Result(ObjectNode payload, List<String> conflicts) {}

    private static final Set<String> ROSTER_FIELDS = Set.of("mode", "blueTeamName", "orangeTeamName");
    private static final Set<String> ROSTER_PLAYER_FIELDS = Set.of("playerName", "side", "bot");
    private static final List<String> COMPARED = List.of("blueScore", "orangeScore", "mode", "blueTeamName", "orangeTeamName");

    private DraftMerge() {}

    static Result merge(ObjectMapper mapper, JsonNode manual, JsonNode scoreboard, JsonNode roster, Function<String, String> canon) {
        ObjectNode out = mapper.createObjectNode();
        List<String> conflicts = new ArrayList<>();
        if (isObj(roster)) roster.fields().forEachRemaining(e -> { if (ROSTER_FIELDS.contains(e.getKey()) && !e.getValue().isNull()) out.set(e.getKey(), e.getValue()); });
        if (isObj(scoreboard)) scoreboard.fields().forEachRemaining(e -> { if (!e.getKey().equals("players") && !e.getValue().isNull()) out.set(e.getKey(), e.getValue()); });
        if (isObj(manual)) {
            manual.fields().forEachRemaining(e -> {
                if (e.getKey().equals("players") || e.getValue().isNull()) return;
                if (COMPARED.contains(e.getKey()) && isObj(scoreboard) && scoreboard.hasNonNull(e.getKey()) && !scoreboard.get(e.getKey()).equals(e.getValue())) {
                    conflicts.add(e.getKey() + ": typed " + e.getValue().asText() + ", scoreboard " + scoreboard.get(e.getKey()).asText());
                }
                out.set(e.getKey(), e.getValue());
            });
        }

        Map<String, ObjectNode> fromRoster = rows(mapper, roster, canon, ROSTER_PLAYER_FIELDS);
        Map<String, ObjectNode> fromBoard = rows(mapper, scoreboard, canon, null);
        Map<String, ObjectNode> typed = rows(mapper, manual, canon, null);
        Map<String, ObjectNode> rows = new LinkedHashMap<>();
        if (!typed.isEmpty()) {
            for (var t : typed.entrySet()) {
                ObjectNode row = mapper.createObjectNode();
                overlay(row, fromRoster.get(t.getKey()));
                overlay(row, fromBoard.get(t.getKey()));
                sideConflict(conflicts, t.getValue(), "typed", fromBoard.get(t.getKey()), "scoreboard");
                sideConflict(conflicts, t.getValue(), "typed", fromRoster.get(t.getKey()), "roster");
                overlay(row, t.getValue());
                rows.put(t.getKey(), row);
            }
            for (var k : fromBoard.keySet()) if (!typed.containsKey(k)) conflicts.add(fromBoard.get(k).get("playerName").asText() + " is on the scoreboard but not in the typed players; ignored");
        } else {
            for (var r : fromRoster.entrySet()) rows.put(r.getKey(), overlay(mapper.createObjectNode(), r.getValue()));
            for (var b : fromBoard.entrySet()) {
                ObjectNode prior = rows.get(b.getKey());
                if (prior != null) sideConflict(conflicts, b.getValue(), "scoreboard", fromRoster.get(b.getKey()), "roster");
                rows.put(b.getKey(), overlay(prior != null ? prior : mapper.createObjectNode(), b.getValue()));
            }
            if (!fromRoster.isEmpty() && !fromBoard.isEmpty()) {
                for (var k : fromRoster.keySet()) if (!fromBoard.containsKey(k)) conflicts.add(fromRoster.get(k).get("playerName").asText() + " is in the roster screenshot but not in the final scoreboard (left and replaced by a bot?)");
                for (var k : fromBoard.keySet()) if (!fromRoster.containsKey(k)) conflicts.add(fromBoard.get(k).get("playerName").asText() + " is on the final scoreboard but not in the roster screenshot");
            }
        }
        if (!rows.isEmpty()) {
            ArrayNode arr = mapper.createArrayNode();
            rows.values().forEach(arr::add);
            out.set("players", arr);
        }
        return new Result(out, conflicts);
    }

    private static void sideConflict(List<String> conflicts, ObjectNode a, String labelA, ObjectNode b, String labelB) {
        if (a == null || b == null || !a.hasNonNull("side") || !b.hasNonNull("side")) return;
        if (!a.get("side").asText().equalsIgnoreCase(b.get("side").asText())) {
            conflicts.add(a.get("playerName").asText() + " side: " + labelA + " " + a.get("side").asText() + ", " + labelB + " " + b.get("side").asText());
        }
    }

    /**
     * Key of a player row inside one layer: the canonical name. Bots are different: several bots may share a name ("Bot") and
     * even sit on both sides, so a bot is keyed by name, side and how many of them came before in the same list.
     */
    static String rowKey(String canonName, JsonNode row, Map<String, Integer> seen) {
        if (!row.path("bot").asBoolean(false)) return canonName;
        String base = canonName + "|bot|" + row.path("side").asText("");
        int n = seen.merge(base, 1, Integer::sum);
        return base + "|" + n;
    }

    private static boolean isObj(JsonNode n) { return n != null && n.isObject(); }

    private static ObjectNode overlay(ObjectNode into, ObjectNode from) {
        if (from != null) from.fields().forEachRemaining(e -> { if (!e.getValue().isNull()) into.set(e.getKey(), e.getValue()); });
        return into;
    }

    /** players of one layer keyed by canonical name, restricted to the allowed fields when given */
    private static Map<String, ObjectNode> rows(ObjectMapper mapper, JsonNode layer, Function<String, String> canon, Set<String> allowed) {
        Map<String, ObjectNode> out = new LinkedHashMap<>();
        Map<String, Integer> seen = new java.util.HashMap<>();
        if (!isObj(layer) || !layer.path("players").isArray()) return out;
        for (JsonNode p : layer.get("players")) {
            if (!p.isObject() || !p.hasNonNull("playerName")) continue;
            ObjectNode row = mapper.createObjectNode();
            p.fields().forEachRemaining(e -> { if ((allowed == null || allowed.contains(e.getKey())) && !e.getValue().isNull()) row.set(e.getKey(), e.getValue()); });
            out.putIfAbsent(rowKey(canon.apply(p.get("playerName").asText()), p, seen), row);
        }
        return out;
    }
}
