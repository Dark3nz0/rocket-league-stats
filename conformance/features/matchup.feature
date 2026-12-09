@BR-MATCHUP
Feature: Team lookup, team profile and matchup
  The chat bot asks who a roster is, how a team does (all matches or finals only), and how two teams compare
  (all time, one session, or finals only).

  Scenario: A team is found by name and by its players
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueTeamName": "{{uid}}-Alpha", "orangeTeamName": "{{uid}}-Beta", "blueScore": 3, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-ma", "side": "BLUE"}, {"playerName": "{{uid}}-mb", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/teams/resolve?name={{uid}}-alpha"
    Then the response status is 200
    And the JSON at "$.hasName" equals true
    And the JSON at "$.name" equals "{{uid}}-Alpha"
    And the JSON at "$.known" equals true
    When I send GET to "/api/v1/teams/resolve?players={{uid}}-ma"
    Then the JSON at "$.name" equals "{{uid}}-Alpha"
    And the JSON at "$.timesTogether" is at least 1
    When I send GET to "/api/v1/teams/resolve?name={{uid}}-nobody"
    Then the response status is 404
    When I send GET to "/api/v1/teams/resolve"
    Then the response status is 400

  Scenario: A roster that never played together is reported as unknown
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-xa", "side": "BLUE"}, {"playerName": "{{uid}}-xb", "side": "BLUE"},
                   {"playerName": "{{uid}}-xc", "side": "ORANGE"}, {"playerName": "{{uid}}-xd", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/teams/resolve?players={{uid}}-xa,{{uid}}-xc"
    Then the response status is 200
    And the JSON at "$.known" equals false
    And the JSON at "$.teamId" is null

  Scenario: Two teams compared overall, in one session and in finals only
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueTeamName": "{{uid}}-Alpha", "orangeTeamName": "{{uid}}-Beta", "blueScore": 3, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-ma", "side": "BLUE"}, {"playerName": "{{uid}}-mb", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day2}}", "blueTeamName": "{{uid}}-Beta", "orangeTeamName": "{{uid}}-Alpha", "blueScore": 2, "orangeScore": 1,
       "blueLed": true, "orangeLed": true, "finalMatch": true,
       "players": [{"playerName": "{{uid}}-mb", "side": "BLUE"}, {"playerName": "{{uid}}-ma", "side": "ORANGE"}]}
      """
    And I send GET to "/api/v1/teams/resolve?name={{uid}}-Alpha"
    And I remember the JSON at "$.teamId" as "alpha"
    And I send GET to "/api/v1/teams/resolve?name={{uid}}-Beta"
    And I remember the JSON at "$.teamId" as "beta"
    When I send GET to "/api/v1/stats/matchup?team1={{alpha}}&team2={{beta}}"
    Then the response status is 200
    And the JSON at "$.meetings" equals 2
    And the JSON at "$.team1Wins" equals 1
    And the JSON at "$.team2Wins" equals 1
    And the JSON at "$.team1.goalsFor" equals 4
    And the JSON at "$.team1.colors.blue" equals 1
    And the JSON at "$.team1.colors.orange" equals 1
    And the JSON at "$.rosca.count" equals 1
    And the JSON at "$.mazapan.count" equals 1
    And the JSON at "$.superRosca.count" equals 2
    And the JSON at "$.superRosca.rate" equals 1.0
    And the JSON at "$.winChance.basedOnMatches" equals 2
    When I send GET to "/api/v1/stats/matchup?team1={{alpha}}&team2={{beta}}&date={{day}}"
    Then the JSON at "$.meetings" equals 1
    And the JSON at "$.team1Wins" equals 1
    When I send GET to "/api/v1/stats/matchup?team1={{alpha}}&team2={{beta}}&finalsOnly=true"
    Then the JSON at "$.meetings" equals 1
    And the JSON at "$.team2Wins" equals 1
    When I send GET to "/api/v1/stats/teams/{{alpha}}/profile"
    Then the JSON at "$.matches" is at least 2
    And the JSON at "$.roscasGiven" is at least 1
    When I send GET to "/api/v1/stats/teams/{{alpha}}/profile?finalsOnly=true"
    Then the JSON at "$.matches" equals 1
    And the JSON at "$.losses" equals 1
    When I send GET to "/api/v1/stats/matchup?team1={{alpha}}&team2={{alpha}}"
    Then the response status is 400
    When I send GET to "/api/v1/stats/matchup?team1={{alpha}}&team2=999999999"
    Then the response status is 404
