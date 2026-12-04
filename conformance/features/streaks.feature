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
