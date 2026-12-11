package com.thursdayrl.api;

import static org.junit.jupiter.api.Assertions.*;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.Map;
import org.junit.jupiter.api.Test;

class DraftMergeTest {
    private final ObjectMapper m = new ObjectMapper();
    private final Map<String, String> aliases = Map.of("vic", "vict0r03");

    private JsonNode j(String s) throws Exception { return m.readTree(s); }

    private DraftMerge.Result merge(String manual, String board, String roster) throws Exception {
        return DraftMerge.merge(m, manual == null ? null : j(manual), board == null ? null : j(board), roster == null ? null : j(roster),
                n -> { String k = n.trim().toLowerCase(); return aliases.getOrDefault(k, k); });
    }

    private JsonNode player(DraftMerge.Result r, String name) {
        for (JsonNode p : r.payload().get("players")) if (p.get("playerName").asText().equalsIgnoreCase(name)) return p;
        return null;
    }

    private static final String ROSTER = """
        {"mode":"2V2","blueScore":0,"orangeScore":0,"players":[
          {"playerName":"Vict0r03","side":"BLUE","points":0,"goals":0},{"playerName":"Mayin","side":"ORANGE","points":0,"goals":0}]}""";
    private static final String BOARD = """
        {"mode":"2V2","blueScore":3,"orangeScore":1,"players":[
          {"playerName":"Vict0r03","side":"BLUE","points":300,"goals":3,"bot":false},{"playerName":"Mayin","side":"ORANGE","points":120,"goals":1,"bot":false}]}""";

    @Test void scenarioA_rosterThenScoreboard_numbersComeFromTheFinalTable() throws Exception {
        var r = merge(null, BOARD, ROSTER);
        assertEquals(3, r.payload().get("blueScore").asInt());
        assertEquals(300, player(r, "Vict0r03").get("points").asInt());
        assertEquals(2, r.payload().get("players").size());
        assertTrue(r.conflicts().isEmpty());
    }

    @Test void scenarioD_rosterOnly_keepsNamesAndSidesIgnoresNumbers() throws Exception {
        var r = merge(null, null, """
            {"mode":"2V2","blueScore":4,"players":[{"playerName":"Vict0r03","side":"BLUE","points":99,"goals":4}]}""");
        assertEquals("2V2", r.payload().get("mode").asText());
        assertFalse(r.payload().has("blueScore"));
        var p = player(r, "Vict0r03");
        assertEquals("BLUE", p.get("side").asText());
        assertFalse(p.has("points"));
    }

    @Test void scenarioB_typedRosterThenScoreboard_aliasMatchesAndTypedWins() throws Exception {
        var r = merge("""
            {"mode":"2V2","players":[{"playerName":"Vic","side":"BLUE"},{"playerName":"Mayin","side":"ORANGE","goals":2}]}""", BOARD, null);
        assertEquals(2, r.payload().get("players").size());
        assertEquals("Vic", player(r, "Vic").get("playerName").asText());
        assertEquals(300, player(r, "Vic").get("points").asInt());
        assertEquals(2, player(r, "Mayin").get("goals").asInt());
    }

    @Test void typedScoreWinsAndConflictIsListed() throws Exception {
        var r = merge("{\"blueScore\":2}", BOARD, null);
        assertEquals(2, r.payload().get("blueScore").asInt());
        assertTrue(r.conflicts().stream().anyMatch(c -> c.startsWith("blueScore")));
    }

    @Test void scenarioC_onlyTyped() throws Exception {
        var r = merge("{\"blueScore\":1,\"players\":[{\"playerName\":\"A\",\"side\":\"BLUE\"}]}", null, null);
        assertEquals(1, r.payload().get("blueScore").asInt());
        assertTrue(r.conflicts().isEmpty());
    }

    @Test void rosterPlayerMissingFromScoreboardIsFlagged_andScoreboardOnlyPlayerIsKept() throws Exception {
        var r = merge(null, """
            {"players":[{"playerName":"Mayin","side":"ORANGE","points":10},{"playerName":"Fury","side":"BLUE","bot":true}]}""", ROSTER);
        assertEquals(3, r.payload().get("players").size());
        assertTrue(r.conflicts().stream().anyMatch(c -> c.contains("Vict0r03") && c.contains("not in the final scoreboard")));
        assertTrue(r.conflicts().stream().anyMatch(c -> c.contains("Fury") && c.contains("not in the roster")));
    }

    @Test void sideDisagreementGoesToTheHigherSource() throws Exception {
        var r = merge(null, "{\"players\":[{\"playerName\":\"Mayin\",\"side\":\"BLUE\",\"points\":5}]}", ROSTER);
        assertEquals("BLUE", player(r, "Mayin").get("side").asText());
        assertTrue(r.conflicts().stream().anyMatch(c -> c.contains("Mayin side")));
    }

    @Test void typedPlayersAreTheMembership_unmatchedScoreboardRowIsIgnoredWithAConflict() throws Exception {
        var r = merge("{\"players\":[{\"playerName\":\"Mayin\",\"side\":\"ORANGE\"}]}", BOARD, null);
        assertEquals(1, r.payload().get("players").size());
        assertTrue(r.conflicts().stream().anyMatch(c -> c.contains("Vict0r03")));
    }

    @Test void severalBotsWithTheSameNameStayDistinct_onBothSides() throws Exception {
        var r = merge("""
            {"players":[{"playerName":"A","side":"BLUE"},{"playerName":"Bot","side":"BLUE","bot":true},{"playerName":"Bot","side":"BLUE","bot":true},
                        {"playerName":"B","side":"ORANGE"},{"playerName":"Bot","side":"ORANGE","bot":true}]}""", null, null);
        assertEquals(5, r.payload().get("players").size());
    }

    @Test void botsFromAScreenshotAreKeptEvenWhenTheyShareAName() throws Exception {
        var r = merge(null, """
            {"players":[{"playerName":"Bot","side":"BLUE","bot":true,"points":5},{"playerName":"Bot","side":"BLUE","bot":true,"points":9}]}""", null);
        assertEquals(2, r.payload().get("players").size());
    }
}
