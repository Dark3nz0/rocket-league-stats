@BR-ERRORS
Feature: Bad requests get a clear status
  A client mistake is a 4xx, never a 500. Every error body is an RFC 9457 problem document (application/problem+json).

  Scenario Outline: Reading with bad input
    When I send GET to "<path>"
    Then the response status is <status>
    And the response is a problem document

    Examples:
      | path                              | status |
      | /api/v1/matches/abc               | 400    |
      | /api/v1/matches/999999999         | 404    |
      | /api/v1/players/999999999         | 404    |
      | /api/v1/matches?from=notadate     | 400    |
      | /api/v1/matches?size=0            | 400    |
      | /api/v1/matches?from=2020-01-01&to=2019-01-01 | 400 |
      | /api/v1/matches?page=-1           | 400    |
      | /api/v1/stats/players?year=abc    | 400    |
      | /api/v1/sessions/2014-99-99       | 400    |
      | /api/v1/records/NOPE              | 404    |
      | /api/v1/teams/999999999/names     | 404    |
      | /api/v1/tournaments/999999999     | 404    |
      | /api/v1/does-not-exist            | 404    |

  Scenario: Methods that do not exist
    When I send DELETE to "/api/v1/matches/1"
    Then the response status is 405
    And the response is a problem document

  Scenario: A body that is not JSON
    When I post the raw body "{not json" to "/api/v1/matches" as "application/json"
    Then the response status is 400
    And the response is a problem document
    When I post the raw body "{{uid}}" to "/api/v1/players" as "text/plain"
    Then the response status is 415
    And the response is a problem document

  Scenario Outline: A match with a broken field
    When I send POST to "/api/v1/matches" with JSON
      """
      <body>
      """
    Then the response status is 400
    And the response is a problem document

    Examples:
      | body                                                                                                                         |
      | {}                                                                                                                           |
      | {"playedOn": "2014-13-45", "blueScore": 1, "orangeScore": 0, "players": [{"playerName": "x", "side": "BLUE"}]}               |
      | {"playedOn": "2014-01-01", "blueScore": "many", "orangeScore": 0, "players": [{"playerName": "x", "side": "BLUE"}]}          |
      | {"playedOn": "2014-01-01", "blueScore": 1, "orangeScore": 0, "players": [{"playerName": "", "side": "BLUE"}]}                |
      | {"playedOn": "2014-01-01", "blueScore": 1, "orangeScore": 0, "players": [{"side": "BLUE"}]}                                  |
      | {"playedOn": "2014-01-01", "blueScore": 1, "orangeScore": 0, "players": [{"playerName": "x", "side": "BLUE", "goals": -3}]}  |

  Scenario: Nothing is stored when a match is rejected
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2014-01-02", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-ok", "side": "BLUE"}, {"playerName": "{{uid}}-bad", "side": "PINK"}]}
      """
    Then the response status is 400
    When I send GET to "/api/v1/players"
    Then the JSON at "$[?(@.name=='{{uid}}-ok')]" does not exist

  Scenario: The page size is capped at 100
    When I send GET to "/api/v1/matches?size=100000"
    Then the response status is 200
    And the JSON at "$.size" equals 100

  Scenario: Business rule and conflict errors are problem documents too
    When I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-Dup"}
      """
    And I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-dup"}
      """
    Then the response status is 409
    And the response is a problem document
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2014-01-03", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-p", "side": "BLUE"}, {"playerName": "{{uid}}-p", "side": "ORANGE"}]}
      """
    Then the response status is 400
    And the response is a problem document
    And the JSON at "$.detail" exists

  Scenario: Validation errors name the fields
    When I send POST to "/api/v1/players" with JSON
      """
      {"name": "   "}
      """
    Then the response status is 400
    And the response is a problem document
    And the JSON at "$.errors[?(@.field=='name')].message" exists

