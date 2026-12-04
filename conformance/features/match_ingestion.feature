@BR-INGEST
Feature: Recording a match
  Every capture channel (form, screenshot, replay tools) creates matches through the same rules.

  Scenario: Record a match with two players per side
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2001-03-01", "mode": "3v3", "blueScore": 3, "orangeScore": 1,
       "players": [
         {"playerName": "{{run}}-a", "side": "BLUE",   "points": 400, "goals": 2, "mvp": true},
         {"playerName": "{{run}}-b", "side": "BLUE",   "points": 250, "goals": 1},
         {"playerName": "{{run}}-c", "side": "ORANGE", "points": 200, "goals": 1},
         {"playerName": "{{run}}-d", "side": "ORANGE", "points": 100}
       ]}
      """
    Then the response status is 201
    And the response header "Location" is present
    And the JSON at "$.winner" equals "BLUE"
    And the JSON at "$.mode" equals "3V3"
    And the JSON at "$.finalMatch" equals false
    And the JSON at "$.players" has 4 items
    And the JSON at "$.players[?(@.name=='{{run}}-a')].mvp" equals true

  Scenario: A recorded match can be read back
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2001-03-02", "blueScore": 0, "orangeScore": 2,
       "players": [{"playerName": "{{run}}-e", "side": "BLUE"}, {"playerName": "{{run}}-f", "side": "ORANGE"}]}
      """
    And I remember the JSON at "$.id" as "matchId"
    When I send GET to "/api/v1/matches/{{matchId}}"
    Then the response status is 200
    And the JSON at "$.winner" equals "ORANGE"
    And the JSON at "$.mode" equals "UNKNOWN"

  Scenario: Unknown match
    When I send GET to "/api/v1/matches/999999999"
    Then the response status is 404

  Scenario: Player names match existing players ignoring case
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{run}}-Ana2"}
      """
    And I remember the JSON at "$.id" as "anaId"
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2001-03-03", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-ana2", "side": "BLUE"}, {"playerName": "{{run}}-g", "side": "ORANGE"}]}
      """
    Then the response status is 201
    And the JSON at "$.players[?(@.side=='BLUE')].playerId" equals {{anaId}}

  Scenario Outline: Invalid matches are rejected
    When I send POST to "/api/v1/matches" with JSON
      """
      <body>
      """
    Then the response status is 400

    Examples:
      | body                                                                                                          |
      | {"playedOn": "2001-03-04", "blueScore": -1, "orangeScore": 0, "players": [{"playerName": "x", "side": "BLUE"}]} |
      | {"blueScore": 1, "orangeScore": 0, "players": [{"playerName": "x", "side": "BLUE"}]}                          |
      | {"playedOn": "2001-03-04", "blueScore": 1, "orangeScore": 0, "players": []}                                   |
      | {"playedOn": "2001-03-04", "blueScore": 1, "orangeScore": 0, "players": [{"playerName": "x", "side": "PINK"}]} |

  Scenario: The same player twice in one match is rejected
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2001-03-05", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-h", "side": "BLUE"}, {"playerName": "{{run}}-H", "side": "ORANGE"}]}
      """
    Then the response status is 400

  Scenario: An external match id can only be imported once
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2001-03-06", "blueScore": 1, "orangeScore": 0, "externalMatchId": "{{run}}-ext-1", "ingestionSource": "BAKKESMOD",
       "players": [{"playerName": "{{run}}-i", "side": "BLUE"}]}
      """
    And the response status is 201
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2001-03-06", "blueScore": 1, "orangeScore": 0, "externalMatchId": "{{run}}-ext-1", "ingestionSource": "BAKKESMOD",
       "players": [{"playerName": "{{run}}-i", "side": "BLUE"}]}
      """
    Then the response status is 409

  Scenario: Matches can be listed by date range
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2001-04-01", "blueScore": 1, "orangeScore": 0, "players": [{"playerName": "{{run}}-j", "side": "BLUE"}]}
      """
    When I send GET to "/api/v1/matches?from=2001-04-01&to=2001-04-01"
    Then the response status is 200
    And the JSON at "$.totalElements" is at least 1
    And the JSON at "$.content[0].playedOn" equals "2001-04-01"
