@BR-METRICS
Feature: Metrics derived from a match
  Winner, rosca, super rosca and comebacks are computed, never typed in.
  Mazapan is the one fact entered by hand: whether each team was ever ahead.

  @BR-METRICS-2
  Scenario: Rosca is a team with 0 goals; every player on it gets it
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2002-01-10", "blueScore": 0, "orangeScore": 3,
       "players": [
         {"playerName": "{{run}}-r1", "side": "BLUE", "saves": 2, "shots": 3, "points": 90},
         {"playerName": "{{run}}-r2", "side": "ORANGE", "goals": 3, "points": 600}
       ]}
      """
    Then the response status is 201
    And the JSON at "$.roscaSide" equals "BLUE"
    When I send GET to "/api/v1/stats/players?from=2002-01-01&to=2002-12-31"
    Then the JSON at "$[?(@.name=='{{run}}-r1')].roscas" equals 1
    And the JSON at "$[?(@.name=='{{run}}-r1')].superRoscas" equals 0
    And the JSON at "$[?(@.name=='{{run}}-r2')].roscas" equals 0

  @BR-METRICS-2
  Scenario: A player with 0 goals on a team that scored has no rosca
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2002-02-10", "blueScore": 2, "orangeScore": 1,
       "players": [
         {"playerName": "{{run}}-z1", "side": "BLUE", "goals": 2, "points": 300},
         {"playerName": "{{run}}-z2", "side": "BLUE", "saves": 3, "points": 150},
         {"playerName": "{{run}}-z3", "side": "ORANGE", "goals": 1, "points": 100}
       ]}
      """
    Then the response status is 201
    And the JSON at "$.roscaSide" is null
    When I send GET to "/api/v1/stats/players?from=2002-02-01&to=2002-02-28"
    Then the JSON at "$[?(@.name=='{{run}}-z1')].roscas" equals 0
    And the JSON at "$[?(@.name=='{{run}}-z2')].roscas" equals 0
    And the JSON at "$[?(@.name=='{{run}}-z2')].superRoscas" equals 0
    And the JSON at "$[?(@.name=='{{run}}-z3')].roscas" equals 0

  @BR-METRICS-2b
  Scenario: Super rosca is a team whose players are all at 0 on the end screen
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2002-01-17", "blueScore": 0, "orangeScore": 2,
       "players": [
         {"playerName": "{{run}}-s1", "side": "BLUE"},
         {"playerName": "{{run}}-s2", "side": "BLUE"},
         {"playerName": "{{run}}-s3", "side": "ORANGE", "goals": 2, "points": 400}
       ]}
      """
    When I send GET to "/api/v1/stats/players?from=2002-01-01&to=2002-12-31"
    Then the JSON at "$[?(@.name=='{{run}}-s1')].superRoscas" equals 1
    And the JSON at "$[?(@.name=='{{run}}-s2')].superRoscas" equals 1
    And the JSON at "$[?(@.name=='{{run}}-s3')].superRoscas" equals 0

  @BR-METRICS-2b
  Scenario: Points do not count for super rosca, only goals, assists, saves and shots
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2002-01-18", "blueScore": 0, "orangeScore": 2,
       "players": [
         {"playerName": "{{run}}-sp1", "side": "BLUE", "points": 120},
         {"playerName": "{{run}}-sp2", "side": "BLUE", "points": 80},
         {"playerName": "{{run}}-sp3", "side": "ORANGE", "goals": 2, "points": 400},
         {"playerName": "{{run}}-sp4", "side": "ORANGE", "points": 50}
       ]}
      """
    When I send GET to "/api/v1/stats/players?from=2002-01-18&to=2002-01-18"
    Then the JSON at "$[?(@.name=='{{run}}-sp1')].superRoscas" equals 1
    And the JSON at "$[?(@.name=='{{run}}-sp2')].superRoscas" equals 1
    And the JSON at "$[?(@.name=='{{run}}-sp3')].superRoscas" equals 0

  Scenario: Mazapan is the team that led and still lost
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2002-01-24", "blueScore": 2, "orangeScore": 3, "blueLed": true, "orangeLed": true,
       "players": [
         {"playerName": "{{run}}-m1", "side": "BLUE", "points": 300},
         {"playerName": "{{run}}-m2", "side": "ORANGE", "points": 350}
       ]}
      """
    Then the response status is 201
    And the JSON at "$.mazapanSide" equals "BLUE"
    When I send GET to "/api/v1/stats/players?from=2002-01-01&to=2002-12-31"
    Then the JSON at "$[?(@.name=='{{run}}-m1')].mazapans" equals 1
    And the JSON at "$[?(@.name=='{{run}}-m1')].comebackWins" equals 0
    And the JSON at "$[?(@.name=='{{run}}-m2')].comebackWins" equals 1
    And the JSON at "$[?(@.name=='{{run}}-m2')].mazapans" equals 0

  Scenario: Without the manual flags there is no mazapan
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2002-01-31", "blueScore": 2, "orangeScore": 3,
       "players": [{"playerName": "{{run}}-n1", "side": "BLUE"}, {"playerName": "{{run}}-n2", "side": "ORANGE"}]}
      """
    Then the response status is 201
    And the JSON at "$.mazapanSide" is null

  Scenario: The winner cannot be recorded as never having been ahead
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2002-02-07", "blueScore": 3, "orangeScore": 1, "blueLed": false,
       "players": [{"playerName": "{{run}}-l1", "side": "BLUE"}, {"playerName": "{{run}}-l2", "side": "ORANGE"}]}
      """
    Then the response status is 400

  Scenario: A draw has no winner and counts as neither win nor loss
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2002-02-14", "blueScore": 2, "orangeScore": 2,
       "players": [{"playerName": "{{run}}-d1", "side": "BLUE"}, {"playerName": "{{run}}-d2", "side": "ORANGE"}]}
      """
    And the JSON at "$.winner" equals "DRAW"
    When I send GET to "/api/v1/stats/players?from=2002-02-14&to=2002-02-14"
    Then the JSON at "$[?(@.name=='{{run}}-d1')].draws" equals 1
    And the JSON at "$[?(@.name=='{{run}}-d1')].wins" equals 0
    And the JSON at "$[?(@.name=='{{run}}-d1')].losses" equals 0
