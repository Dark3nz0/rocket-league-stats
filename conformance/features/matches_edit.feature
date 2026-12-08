@BR-MATCH-EDIT
Feature: Fixing and deleting matches
  A match can be corrected with PUT (the whole match is replaced). Delete is soft: the match disappears from lists and
  statistics but stays in the database and can be restored. Nothing is ever removed for good.

  Scenario: A typo in a player name is fixed by replacing the match
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 2, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-Mari", "side": "BLUE", "goals": 2}, {"playerName": "{{uid}}-Rival", "side": "ORANGE"}]}
      """
    And I remember the JSON at "$.id" as "mid"
    When I send PUT to "/api/v1/matches/{{mid}}" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 3, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-Marino", "side": "BLUE", "goals": 3}, {"playerName": "{{uid}}-Rival", "side": "ORANGE"}]}
      """
    Then the response status is 200
    And the JSON at "$.blueScore" equals 3
    And the JSON at "$.players" has 2 items
    And the JSON at "$.players[?(@.name=='{{uid}}-Marino')].goals" equals 3
    And the JSON at "$.players[?(@.name=='{{uid}}-Mari')]" does not exist
    When I send GET to "/api/v1/matches/{{mid}}"
    Then the JSON at "$.players[?(@.name=='{{uid}}-Marino')]" exists
    When I send GET to "/api/v1/sessions/{{day}}"
    Then the JSON at "$.summary.matches" equals 1

  Scenario: Editing a final crowns the new winner
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "finalMatch": true, "blueTeamName": "{{uid}}-Red", "orangeTeamName": "{{uid}}-Blu", "blueScore": 3, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-f1", "side": "BLUE"}, {"playerName": "{{uid}}-f2", "side": "ORANGE"}]}
      """
    And I remember the JSON at "$.id" as "mid"
    When I send GET to "/api/v1/sessions/{{day}}"
    Then the JSON at "$.champion.name" equals "{{uid}}-Red"
    When I send PUT to "/api/v1/matches/{{mid}}" with JSON
      """
      {"playedOn": "{{day}}", "finalMatch": true, "blueTeamName": "{{uid}}-Red", "orangeTeamName": "{{uid}}-Blu", "blueScore": 1, "orangeScore": 3,
       "players": [{"playerName": "{{uid}}-f1", "side": "BLUE"}, {"playerName": "{{uid}}-f2", "side": "ORANGE"}]}
      """
    Then the response status is 200
    When I send GET to "/api/v1/sessions/{{day}}"
    Then the JSON at "$.champion.name" equals "{{uid}}-Blu"
    And the JSON at "$.summary.finals" equals 1

  Scenario: An edit cannot create a second final on the same night
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "finalMatch": true, "blueScore": 2, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-g1", "side": "BLUE"}, {"playerName": "{{uid}}-g2", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 2, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-g1", "side": "BLUE"}, {"playerName": "{{uid}}-g2", "side": "ORANGE"}]}
      """
    And I remember the JSON at "$.id" as "plain"
    When I send PUT to "/api/v1/matches/{{plain}}" with JSON
      """
      {"playedOn": "{{day}}", "finalMatch": true, "blueScore": 2, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-g1", "side": "BLUE"}, {"playerName": "{{uid}}-g2", "side": "ORANGE"}]}
      """
    Then the response status is 409

  Scenario: A bad edit changes nothing, and unknown matches are 404
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 2, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-h1", "side": "BLUE"}, {"playerName": "{{uid}}-h2", "side": "ORANGE"}]}
      """
    And I remember the JSON at "$.id" as "mid"
    When I send PUT to "/api/v1/matches/{{mid}}" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": -4, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-h1", "side": "BLUE"}]}
      """
    Then the response status is 400
    And the response is a problem document
    When I send GET to "/api/v1/matches/{{mid}}"
    Then the JSON at "$.blueScore" equals 2
    When I send PUT to "/api/v1/matches/999999999" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 1, "orangeScore": 0, "players": [{"playerName": "x", "side": "BLUE"}]}
      """
    Then the response status is 404

  Scenario: A deleted match leaves lists and statistics and can be restored
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 5, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-d1", "side": "BLUE", "goals": 5}, {"playerName": "{{uid}}-d2", "side": "ORANGE"}]}
      """
    And I remember the JSON at "$.id" as "mid"
    When I send GET to "/api/v1/sessions/{{day}}"
    Then the JSON at "$.summary.matches" equals 1
    And the JSON at "$.summary.roscas" equals 1
    When I send DELETE to "/api/v1/matches/{{mid}}"
    Then the response status is 204
    When I send GET to "/api/v1/matches/{{mid}}"
    Then the response status is 404
    When I send GET to "/api/v1/sessions/{{day}}"
    Then the response status is 404
    When I send GET to "/api/v1/stats/players?from={{day}}&to={{day}}"
    Then the JSON at "$[?(@.name=='{{uid}}-d1')]" does not exist
    When I send DELETE to "/api/v1/matches/{{mid}}"
    Then the response status is 404
    When I send POST to "/api/v1/matches/{{mid}}/restore"
    Then the response status is 200
    And the JSON at "$.blueScore" equals 5
    When I send GET to "/api/v1/sessions/{{day}}"
    Then the JSON at "$.summary.roscas" equals 1
    When I send POST to "/api/v1/matches/{{mid}}/restore"
    Then the response status is 404

  Scenario: Deleting a final removes its champion and restoring brings it back
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "finalMatch": true, "blueTeamName": "{{uid}}-Kings", "orangeTeamName": "{{uid}}-Pawns", "blueScore": 4, "orangeScore": 2,
       "players": [{"playerName": "{{uid}}-k1", "side": "BLUE"}, {"playerName": "{{uid}}-k2", "side": "ORANGE"}]}
      """
    And I remember the JSON at "$.id" as "mid"
    When I send DELETE to "/api/v1/matches/{{mid}}"
    Then the response status is 204
    When I send GET to "/api/v1/stats/finals/players?from={{day}}&to={{day}}"
    Then the JSON at "$[?(@.name=='{{uid}}-k1')]" does not exist
    When I send POST to "/api/v1/matches/{{mid}}/restore"
    Then the response status is 200
    When I send GET to "/api/v1/sessions/{{day}}"
    Then the JSON at "$.champion.name" equals "{{uid}}-Kings"

  Scenario: The audit log shows who deleted a match
    Given I set the request header "X-Actor" to "{{uid}}-ops"
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-a1", "side": "BLUE"}, {"playerName": "{{uid}}-a2", "side": "ORANGE"}]}
      """
    And I remember the JSON at "$.id" as "mid"
    When I send DELETE to "/api/v1/matches/{{mid}}"
    Then the response status is 204
    When I send GET to "/api/v1/admin/audit?table=matches&rowPk={{mid}}"
    Then the JSON at "$[?(@.action=='UPDATE')].changedBy" equals "{{uid}}-ops"
