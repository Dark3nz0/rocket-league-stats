@BR-STREAKS
Feature: Win and loss streaks
  Streaks follow match order (session date, then recording order). A draw breaks a streak.

  Scenario: Longest win and loss streaks
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2006-01-05", "blueScore": 2, "orangeScore": 1, "players": [{"playerName": "{{run}}-w", "side": "BLUE"}, {"playerName": "{{run}}-x", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2006-01-12", "blueScore": 2, "orangeScore": 1, "players": [{"playerName": "{{run}}-w", "side": "BLUE"}, {"playerName": "{{run}}-x", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2006-01-19", "blueScore": 2, "orangeScore": 1, "players": [{"playerName": "{{run}}-w", "side": "BLUE"}, {"playerName": "{{run}}-x", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2006-01-26", "blueScore": 0, "orangeScore": 1, "players": [{"playerName": "{{run}}-w", "side": "BLUE"}, {"playerName": "{{run}}-x", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/stats/players?from=2006-01-01&to=2006-12-31"
    Then the JSON at "$[?(@.name=='{{run}}-w')].longestWinStreak" equals 3
    And the JSON at "$[?(@.name=='{{run}}-w')].longestLossStreak" equals 1
    And the JSON at "$[?(@.name=='{{run}}-x')].longestWinStreak" equals 1
    And the JSON at "$[?(@.name=='{{run}}-x')].longestLossStreak" equals 3

  Scenario: A draw breaks a streak
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2006-02-02", "blueScore": 1, "orangeScore": 0, "players": [{"playerName": "{{run}}-y", "side": "BLUE"}, {"playerName": "{{run}}-z", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2006-02-09", "blueScore": 1, "orangeScore": 1, "players": [{"playerName": "{{run}}-y", "side": "BLUE"}, {"playerName": "{{run}}-z", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2006-02-16", "blueScore": 1, "orangeScore": 0, "players": [{"playerName": "{{run}}-y", "side": "BLUE"}, {"playerName": "{{run}}-z", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/stats/players?from=2006-02-01&to=2006-02-28"
    Then the JSON at "$[?(@.name=='{{run}}-y')].longestWinStreak" equals 1

  Scenario: A night the player missed does not break the streak
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{year}}-03-05", "blueScore": 2, "orangeScore": 1, "players": [{"playerName": "{{uid}}-m", "side": "BLUE"}, {"playerName": "{{uid}}-n", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{year}}-03-12", "blueScore": 2, "orangeScore": 1, "players": [{"playerName": "{{uid}}-o", "side": "BLUE"}, {"playerName": "{{uid}}-n", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{year}}-03-19", "blueScore": 2, "orangeScore": 1, "players": [{"playerName": "{{uid}}-m", "side": "BLUE"}, {"playerName": "{{uid}}-n", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/stats/players?from={{year}}-01-01&to={{year}}-12-31"
    Then the JSON at "$[?(@.name=='{{uid}}-m')].longestWinStreak" equals 2
    And the JSON at "$[?(@.name=='{{uid}}-n')].longestLossStreak" equals 3

  Scenario: A single match is a streak of one
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 2, "orangeScore": 1, "players": [{"playerName": "{{uid}}-s1", "side": "BLUE"}, {"playerName": "{{uid}}-s2", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/stats/players?from={{day}}&to={{day}}"
    Then the JSON at "$[?(@.name=='{{uid}}-s1')].longestWinStreak" equals 1
    And the JSON at "$[?(@.name=='{{uid}}-s1')].longestLossStreak" equals 0
    And the JSON at "$[?(@.name=='{{uid}}-s2')].longestLossStreak" equals 1

