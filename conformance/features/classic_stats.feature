@BR-STATS
Feature: The classic scoreboard stats
  Per player per match: points (the in-game Score), goals, assists, saves, shots. They roll up per player,
  per team, per period and for finals.

  Background:
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2007-03-01", "blueScore": 3, "orangeScore": 1,
       "players": [
         {"playerName": "{{uid}}-c1", "side": "BLUE", "points": 500, "goals": 2, "assists": 1, "saves": 3, "shots": 5},
         {"playerName": "{{uid}}-c2", "side": "BLUE", "points": 300, "goals": 1, "assists": 0, "saves": 1, "shots": 2},
         {"playerName": "{{uid}}-c3", "side": "ORANGE", "points": 200, "goals": 1, "assists": 0, "saves": 4, "shots": 3}
       ]}
      """

  Scenario: All five stats are returned with the match
    Then the JSON at "$.players[?(@.name=='{{uid}}-c1')].points" equals 500
    And the JSON at "$.players[?(@.name=='{{uid}}-c1')].goals" equals 2
    And the JSON at "$.players[?(@.name=='{{uid}}-c1')].assists" equals 1
    And the JSON at "$.players[?(@.name=='{{uid}}-c1')].saves" equals 3
    And the JSON at "$.players[?(@.name=='{{uid}}-c1')].shots" equals 5

  Scenario: Player totals and averages
    When I send GET to "/api/v1/stats/players?from=2007-01-01&to=2007-12-31"
    Then the JSON at "$[?(@.name=='{{uid}}-c1')].points" equals 500
    And the JSON at "$[?(@.name=='{{uid}}-c1')].goals" equals 2
    And the JSON at "$[?(@.name=='{{uid}}-c1')].assists" equals 1
    And the JSON at "$[?(@.name=='{{uid}}-c1')].saves" equals 3
    And the JSON at "$[?(@.name=='{{uid}}-c1')].shots" equals 5
    And the JSON at "$[?(@.name=='{{uid}}-c1')].avgPoints" equals 500.0
    And the JSON at "$[?(@.name=='{{uid}}-c1')].shootingPct" equals 0.4

  Scenario: Team totals add up the team's players
    When I send GET to "/api/v1/stats/teams"
    Then the JSON at "$[?(@.name=='{{uid}}-c1 / {{uid}}-c2')].points" equals 800
    And the JSON at "$[?(@.name=='{{uid}}-c1 / {{uid}}-c2')].assists" equals 1
    And the JSON at "$[?(@.name=='{{uid}}-c1 / {{uid}}-c2')].saves" equals 4
    And the JSON at "$[?(@.name=='{{uid}}-c1 / {{uid}}-c2')].shots" equals 7
    And the JSON at "$[?(@.name=='{{uid}}-c1 / {{uid}}-c2')].goals_for" equals 3

  Scenario: Period views carry the same stats
    When I send GET to "/api/v1/stats/players/periods?type=QUARTER"
    Then the JSON at "$[?(@.name=='{{uid}}-c1' & @.period_start=='2007-01-01')].points" equals 500
    And the JSON at "$[?(@.name=='{{uid}}-c1' & @.period_start=='2007-01-01')].shots" equals 5
    And the JSON at "$[?(@.name=='{{uid}}-c1' & @.period_start=='2007-01-01')].assists" equals 1
    When I send GET to "/api/v1/stats/teams/periods?type=QUARTER"
    Then the JSON at "$[?(@.name=='{{uid}}-c1 / {{uid}}-c2' & @.period_start=='2007-01-01')].shots" equals 7

  Scenario: Negative stats are rejected
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2007-03-08", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-neg", "side": "BLUE", "shots": -1}]}
      """
    Then the response status is 400
