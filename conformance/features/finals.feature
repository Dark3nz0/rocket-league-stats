@BR-FINALS
Feature: La final final
  The last match of a session. Its winner is crowned: a title is recorded, and the team gets a name,
  a logo and a scene if it does not have them yet. Finals have their own statistics.

  Scenario: Winning a final crowns an unnamed team and names it
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "finalMatch": true, "blueScore": 4, "orangeScore": 2,
       "players": [{"playerName": "{{run}}-f1a", "side": "BLUE"}, {"playerName": "{{run}}-f1b", "side": "BLUE"},
                   {"playerName": "{{run}}-f1c", "side": "ORANGE"}, {"playerName": "{{run}}-f1d", "side": "ORANGE"}],
       "crowning": {"teamName": "{{run}}-Los Cracks", "logoUrl": "https://example.com/{{run}}/logo.png"}}
      """
    Then the response status is 201
    And the JSON at "$.finalMatch" equals true
    And the JSON at "$.blueTeam" equals "{{run}}-Los Cracks"
    And the JSON at "$.crowning.championshipId" exists
    And the JSON at "$.crowning.teamLabel" equals "{{run}}-Los Cracks"
    And the JSON at "$.crowning.needsName" equals false
    And the JSON at "$.crowning.needsLogo" equals false
    And the JSON at "$.crowning.needsScene" equals true
    When I send GET to "/api/v1/teams"
    Then the JSON at "$[?(@.name=='{{run}}-Los Cracks')].hasName" equals true
    And the JSON at "$[?(@.name=='{{run}}-Los Cracks')].logoUrl" equals "https://example.com/{{run}}/logo.png"
    When I send GET to "/api/v1/stats/finals/crowning-todo"
    Then the JSON at "$[?(@.label=='{{run}}-Los Cracks' & @.needs_scene==true)]" exists

  Scenario: Crowning never renames a team that already has a name
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "finalMatch": true, "blueTeamName": "{{run}}-Named", "blueScore": 3, "orangeScore": 1,
       "players": [{"playerName": "{{run}}-f2a", "side": "BLUE"}, {"playerName": "{{run}}-f2b", "side": "ORANGE"}],
       "crowning": {"teamName": "{{run}}-Other"}}
      """
    Then the response status is 201
    And the JSON at "$.crowning.teamLabel" equals "{{run}}-Named"
    And the JSON at "$.crowning.needsName" equals false

  Scenario: A final cannot end in a draw
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "finalMatch": true, "blueScore": 2, "orangeScore": 2,
       "players": [{"playerName": "{{run}}-f3a", "side": "BLUE"}, {"playerName": "{{run}}-f3b", "side": "ORANGE"}]}
      """
    Then the response status is 400

  Scenario: Finals statistics count only finals
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{year}}-02-05", "finalMatch": true, "blueTeamName": "{{run}}-FT", "orangeTeamName": "{{run}}-FU", "blueScore": 3, "orangeScore": 1,
       "players": [{"playerName": "{{run}}-fa", "side": "BLUE"}, {"playerName": "{{run}}-fb", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{year}}-05-08", "finalMatch": true, "blueTeamName": "{{run}}-FT", "orangeTeamName": "{{run}}-FU", "blueScore": 1, "orangeScore": 3,
       "players": [{"playerName": "{{run}}-fa", "side": "BLUE"}, {"playerName": "{{run}}-fb", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{year}}-05-15", "blueTeamName": "{{run}}-FT", "orangeTeamName": "{{run}}-FU", "blueScore": 5, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-fa", "side": "BLUE"}, {"playerName": "{{run}}-fb", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/stats/finals/teams?year={{year}}"
    Then the response status is 200
    And the JSON at "$[?(@.name=='{{run}}-FT')].finals_played" equals 2
    And the JSON at "$[?(@.name=='{{run}}-FT')].finals_won" equals 1
    And the JSON at "$[?(@.name=='{{run}}-FT')].finals_lost" equals 1
    And the JSON at "$[?(@.name=='{{run}}-FU')].finals_won" equals 1
    When I send GET to "/api/v1/stats/finals/players?year={{year}}"
    Then the JSON at "$[?(@.name=='{{run}}-fa')].finals_played" equals 2
    And the JSON at "$[?(@.name=='{{run}}-fa')].finals_won" equals 1
    When I send GET to "/api/v1/stats/players?year={{year}}"
    Then the JSON at "$[?(@.name=='{{run}}-fa')].matchesPlayed" equals 3

  Scenario: Finals can be listed on their own
    When I send GET to "/api/v1/matches?finalsOnly=true&from=1000-01-01&to=9999-12-31"
    Then the response status is 200
    And the JSON at "$.content[?(@.finalMatch==false)]" does not exist

  Scenario: Only one final per session date
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "finalMatch": true, "blueScore": 2, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-o1", "side": "BLUE"}, {"playerName": "{{uid}}-o2", "side": "ORANGE"}]}
      """
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "finalMatch": true, "blueScore": 1, "orangeScore": 3,
       "players": [{"playerName": "{{uid}}-o1", "side": "BLUE"}, {"playerName": "{{uid}}-o2", "side": "ORANGE"}]}
      """
    Then the response status is 409
    When I send GET to "/api/v1/stats/finals/players?from={{day}}&to={{day}}"
    Then the JSON at "$[?(@.name=='{{uid}}-o1')].finals_played" equals 1
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-o1", "side": "BLUE"}, {"playerName": "{{uid}}-o2", "side": "ORANGE"}]}
      """
    Then the response status is 201
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day2}}", "finalMatch": true, "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-o1", "side": "BLUE"}, {"playerName": "{{uid}}-o2", "side": "ORANGE"}]}
      """
    Then the response status is 201

  Scenario: A session without a final is fine
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 2, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-nf1", "side": "BLUE"}, {"playerName": "{{uid}}-nf2", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/sessions/{{day}}"
    Then the response status is 200
    And the JSON at "$.summary.matches" equals 1
    And the JSON at "$.summary.finals" equals 0
    And the JSON at "$.champion" is null
