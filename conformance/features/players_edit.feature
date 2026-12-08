@BR-PLAYERS
Feature: Player profile, rename, aliases and merge
  A player can be renamed, deactivated and merged with a duplicate. Old names stay as aliases, so typing one
  never creates a second player.

  Scenario: Profile and match history
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 2, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-pr1", "side": "BLUE", "goals": 2, "mvp": true}, {"playerName": "{{uid}}-pr2", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day2}}", "blueScore": 0, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-pr1", "side": "BLUE"}, {"playerName": "{{uid}}-pr2", "side": "ORANGE"}]}
      """
    And I send GET to "/api/v1/players"
    And I remember the JSON at "$[?(@.name=='{{uid}}-pr1')].id" as "pid"
    When I send GET to "/api/v1/players/{{pid}}"
    Then the response status is 200
    And the JSON at "$.name" equals "{{uid}}-pr1"
    And the JSON at "$.matches" equals 2
    And the JSON at "$.aliases" has 0 items
    When I send GET to "/api/v1/players/{{pid}}/matches"
    Then the JSON at "$" has 2 items
    And the JSON at "$[?(@.result=='WIN')].goals" equals 2
    When I send GET to "/api/v1/players/{{pid}}/matches?size=1&page=1"
    Then the JSON at "$" has 1 items
    When I send GET to "/api/v1/players/999999999"
    Then the response status is 404

  Scenario: A renamed player keeps the old name as an alias
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-Mari"}
      """
    And I remember the JSON at "$.id" as "pid"
    When I send PUT to "/api/v1/players/{{pid}}" with JSON
      """
      {"name": "{{uid}}-Marino"}
      """
    Then the response status is 200
    And the JSON at "$.name" equals "{{uid}}-Marino"
    And the JSON at "$.aliases" contains "{{uid}}-Mari"
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-mari", "side": "BLUE"}, {"playerName": "{{uid}}-foe", "side": "ORANGE"}]}
      """
    Then the response status is 201
    And the JSON at "$.players[?(@.name=='{{uid}}-Marino')].playerId" equals {{pid}}
    When I send GET to "/api/v1/players/{{pid}}"
    Then the JSON at "$.matches" equals 1

  Scenario: Names are unique across players and aliases
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-One"}
      """
    And I remember the JSON at "$.id" as "one"
    And I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-Two"}
      """
    And I remember the JSON at "$.id" as "two"
    When I send POST to "/api/v1/players/{{one}}/aliases" with JSON
      """
      {"alias": "{{uid}}-Uno"}
      """
    Then the response status is 201
    And the JSON at "$.aliases" contains "{{uid}}-Uno"
    When I send POST to "/api/v1/players/{{two}}/aliases" with JSON
      """
      {"alias": "{{uid}}-uno"}
      """
    Then the response status is 409
    When I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-UNO"}
      """
    Then the response status is 409
    When I send PUT to "/api/v1/players/{{two}}" with JSON
      """
      {"name": "{{uid}}-one"}
      """
    Then the response status is 409
    When I send DELETE to "/api/v1/players/{{one}}/aliases/{{uid}}-Uno"
    Then the response status is 204
    When I send GET to "/api/v1/players/{{one}}"
    Then the JSON at "$.aliases" has 0 items

  Scenario: A player can be deactivated
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-Idle"}
      """
    And I remember the JSON at "$.id" as "pid"
    When I send PUT to "/api/v1/players/{{pid}}" with JSON
      """
      {"active": false}
      """
    Then the response status is 200
    And the JSON at "$.active" equals false
    And the JSON at "$.name" equals "{{uid}}-Idle"

  Scenario: Merging a duplicate moves everything and keeps its name as an alias
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 3, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-Vict0r", "side": "BLUE", "goals": 3}, {"playerName": "{{uid}}-opp", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day2}}", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-Vic", "side": "BLUE", "goals": 1}, {"playerName": "{{uid}}-opp", "side": "ORANGE"}]}
      """
    And I send GET to "/api/v1/players"
    And I remember the JSON at "$[?(@.name=='{{uid}}-Vict0r')].id" as "keep"
    And I remember the JSON at "$[?(@.name=='{{uid}}-Vic')].id" as "dupe"
    When I send POST to "/api/v1/players/{{dupe}}/merge" with JSON
      """
      {"intoPlayerId": {{keep}}}
      """
    Then the response status is 200
    And the JSON at "$.id" equals {{keep}}
    And the JSON at "$.matches" equals 2
    And the JSON at "$.aliases" contains "{{uid}}-Vic"
    When I send GET to "/api/v1/players/{{dupe}}"
    Then the response status is 404
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day3}}", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-vic", "side": "BLUE"}, {"playerName": "{{uid}}-opp", "side": "ORANGE"}]}
      """
    Then the response status is 201
    When I send GET to "/api/v1/players/{{keep}}"
    Then the JSON at "$.matches" equals 3

  Scenario: Merges that are not allowed
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-m1", "side": "BLUE"}, {"playerName": "{{uid}}-m2", "side": "BLUE"},
                   {"playerName": "{{uid}}-m3", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-Robo", "bot": true}
      """
    And I remember the JSON at "$.id" as "bot"
    And I send GET to "/api/v1/players"
    And I remember the JSON at "$[?(@.name=='{{uid}}-m1')].id" as "m1"
    And I remember the JSON at "$[?(@.name=='{{uid}}-m2')].id" as "m2"
    When I send POST to "/api/v1/players/{{m1}}/merge" with JSON
      """
      {"intoPlayerId": {{m2}}}
      """
    Then the response status is 409
    When I send POST to "/api/v1/players/{{m1}}/merge" with JSON
      """
      {"intoPlayerId": {{m1}}}
      """
    Then the response status is 400
    When I send POST to "/api/v1/players/{{m1}}/merge" with JSON
      """
      {"intoPlayerId": {{bot}}}
      """
    Then the response status is 400
    When I send POST to "/api/v1/players/{{m1}}/merge" with JSON
      """
      {"intoPlayerId": 999999999}
      """
    Then the response status is 404
    When I send GET to "/api/v1/players/{{m1}}"
    Then the response status is 200
