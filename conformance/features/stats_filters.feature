@BR-STATS-FILTERS
Feature: Leaderboard filters
  Player and team leaderboards can be narrowed by game mode, championship matches only, team colour,
  quarter and "the last N sessions", on top of the date filters.

  Background:
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "mode": "2v2", "blueScore": 2, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-sf1", "side": "BLUE"}, {"playerName": "{{uid}}-sf2", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "mode": "3v3", "blueScore": 1, "orangeScore": 3,
       "players": [{"playerName": "{{uid}}-sf1", "side": "ORANGE"}, {"playerName": "{{uid}}-sf2", "side": "BLUE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "mode": "3v3", "finalMatch": true, "blueTeamName": "{{uid}}-SfT", "orangeTeamName": "{{uid}}-SfU", "blueScore": 4, "orangeScore": 2,
       "players": [{"playerName": "{{uid}}-sf1", "side": "BLUE"}, {"playerName": "{{uid}}-sf2", "side": "ORANGE"}]}
      """

  Scenario: Game mode, in any case
    When I send GET to "/api/v1/stats/players?from={{day}}&to={{day}}"
    Then the JSON at "$[?(@.name=='{{uid}}-sf1')].matchesPlayed" equals 3
    When I send GET to "/api/v1/stats/players?from={{day}}&to={{day}}&mode=2v2"
    Then the JSON at "$[?(@.name=='{{uid}}-sf1')].matchesPlayed" equals 1
    When I send GET to "/api/v1/stats/players?from={{day}}&to={{day}}&mode=3V3"
    Then the JSON at "$[?(@.name=='{{uid}}-sf1')].matchesPlayed" equals 2
    When I send GET to "/api/v1/stats/players?from={{day}}&to={{day}}&mode=4v4"
    Then the JSON at "$[?(@.name=='{{uid}}-sf1')]" does not exist

  Scenario: Championship matches only
    When I send GET to "/api/v1/stats/players?from={{day}}&to={{day}}&finalsOnly=true"
    Then the JSON at "$[?(@.name=='{{uid}}-sf1')].matchesPlayed" equals 1
    And the JSON at "$[?(@.name=='{{uid}}-sf1')].wins" equals 1

  Scenario: Team colour
    When I send GET to "/api/v1/stats/players?from={{day}}&to={{day}}&side=BLUE"
    Then the JSON at "$[?(@.name=='{{uid}}-sf1')].matchesPlayed" equals 2
    When I send GET to "/api/v1/stats/players?from={{day}}&to={{day}}&side=orange"
    Then the JSON at "$[?(@.name=='{{uid}}-sf1')].matchesPlayed" equals 1
    And the JSON at "$[?(@.name=='{{uid}}-sf1')].wins" equals 1

  Scenario: Filters combine
    When I send GET to "/api/v1/stats/players?from={{day}}&to={{day}}&mode=3v3&side=BLUE"
    Then the JSON at "$[?(@.name=='{{uid}}-sf1')].matchesPlayed" equals 1

  Scenario: Team leaderboard uses the same filters
    When I send GET to "/api/v1/stats/teams?from={{day}}&to={{day}}&finalsOnly=true"
    Then the JSON at "$[?(@.name=='{{uid}}-SfT')].matches_played" equals 1
    And the JSON at "$[?(@.name=='{{uid}}-SfT')].wins" equals 1
    And the JSON at "$[?(@.name=='{{uid}}-SfT')].championships" equals 1
    When I send GET to "/api/v1/stats/teams?from={{day}}&to={{day}}"
    Then the JSON at "$[?(@.name=='{{uid}}-SfT')].matches_played" equals 3
    When I send GET to "/api/v1/stats/teams?from={{day}}&to={{day}}&mode=4v4"
    Then the JSON at "$[?(@.name=='{{uid}}-SfT')]" does not exist

  Scenario Outline: A filter with a bad value
    When I send GET to "/api/v1/stats/players?<query>"
    Then the response status is 400
    And the response is a problem document
    When I send GET to "/api/v1/stats/teams?<query>"
    Then the response status is 400

    Examples:
      | query            |
      | mode=best        |
      | side=GREEN       |
      | quarter=5        |
      | quarter=0        |
      | lastSessions=0   |

  Scenario: A quarter of the year
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{year}}-02-10", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-q1", "side": "BLUE"}, {"playerName": "{{uid}}-q2", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{year}}-05-10", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-q1", "side": "BLUE"}, {"playerName": "{{uid}}-q2", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/stats/players?year={{year}}"
    Then the JSON at "$[?(@.name=='{{uid}}-q1')].matchesPlayed" equals 2
    When I send GET to "/api/v1/stats/players?year={{year}}&quarter=2"
    Then the JSON at "$[?(@.name=='{{uid}}-q1')].matchesPlayed" equals 1
    When I send GET to "/api/v1/stats/players?year={{year}}&quarter=3"
    Then the JSON at "$[?(@.name=='{{uid}}-q1')]" does not exist

  Scenario: The last sessions
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2100-12-30", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-ls1", "side": "BLUE"}, {"playerName": "{{uid}}-ls2", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2100-12-31", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-ls3", "side": "BLUE"}, {"playerName": "{{uid}}-ls2", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/stats/players?lastSessions=1"
    Then the JSON at "$[?(@.name=='{{uid}}-ls3')].matchesPlayed" equals 1
    And the JSON at "$[?(@.name=='{{uid}}-ls2')].matchesPlayed" equals 1
    And the JSON at "$[?(@.name=='{{uid}}-ls1')]" does not exist
    When I send GET to "/api/v1/stats/players?lastSessions=2"
    Then the JSON at "$[?(@.name=='{{uid}}-ls2')].matchesPlayed" equals 2
    And the JSON at "$[?(@.name=='{{uid}}-ls1')].matchesPlayed" equals 1
