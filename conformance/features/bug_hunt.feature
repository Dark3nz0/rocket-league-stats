@BR-ERRORS
Feature: Odd input is a 4xx, never a 500, and never stored wrongly
  Regression scenarios from a bug hunt: bad drafts, out-of-range years and pages, values too long for a column,
  one human under two spellings, blank external ids.

  Scenario: A draft patched with a bad date is a 400
    When I send POST to "/api/v1/matches/drafts" with JSON
      """
      {"matchDate": "2031-01-02"}
      """
    And I remember the JSON at "$.id" as "did"
    And I send PATCH to "/api/v1/matches/drafts/{{did}}" with JSON
      """
      {"playedOn": "not-a-date"}
      """
    Then the response status is 400
    And the response is a problem document

  Scenario: A draft confirmed with a body that is not an object is a 400
    When I send POST to "/api/v1/matches/drafts" with JSON
      """
      {"matchDate": "2031-01-03"}
      """
    And I remember the JSON at "$.id" as "did"
    And I send POST to "/api/v1/matches/drafts/{{did}}/confirm" with JSON
      """
      [1]
      """
    Then the response status is 400
    And the response is a problem document

  Scenario: A draft with a null player is a 400 on confirm and on POST /matches
    When I send POST to "/api/v1/matches/drafts" with JSON
      """
      {"matchDate": "2031-01-04", "payload": {"playedOn": "2031-01-04", "blueScore": 1, "orangeScore": 0, "players": [null]}}
      """
    And I remember the JSON at "$.id" as "did"
    And I send POST to "/api/v1/matches/drafts/{{did}}/confirm"
    Then the response status is 400
    And the response is a problem document
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2031-01-04", "blueScore": 1, "orangeScore": 0, "players": [null]}
      """
    Then the response status is 400
    And the response is a problem document

  Scenario Outline: Out-of-range or inverted bounds on statistics are a 400
    When I send GET to "<path>"
    Then the response status is 400
    And the response is a problem document

    Examples:
      | path                                                     |
      | /api/v1/stats/players?year=1000000000                    |
      | /api/v1/stats/teams?year=1000000000                      |
      | /api/v1/stats/finals/teams?year=1000000000               |
      | /api/v1/stats/finals/teams?from=2031-02-02&to=2031-02-01 |
      | /api/v1/stats/finals/players?from=2031-02-02&to=2031-02-01 |
      | /api/v1/sessions?from=2031-02-02&to=2031-02-01           |
      | /api/v1/stats/players/streaks?bots=bogus                 |
      | /api/v1/matches?page=2147483647&size=100                 |
      | /api/v1/teams/resolve?players=,                          |

  Scenario: Values too long for their column are a 400, not a conflict
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2031-03-01", "blueScore": 1, "orangeScore": 0, "mode": "{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}{{uid}}",
       "players": [{"playerName": "{{uid}}-long", "side": "BLUE"}]}
      """
    Then the response status is 400
    And the response is a problem document

  Scenario: The same human under two spellings cannot play for both sides
    When I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-orig"}
      """
    And I remember the JSON at "$.id" as "pid"
    And I send POST to "/api/v1/players/{{pid}}/aliases" with JSON
      """
      {"alias": "{{uid}}-al"}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2031-04-01", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-orig", "side": "BLUE"}, {"playerName": "{{uid}}-al", "side": "ORANGE"}]}
      """
    Then the response status is 400
    And the response is a problem document
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2031-04-01", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-orig", "side": "BLUE"}, {"playerName": "{{uid}}-al", "side": "BLUE"}]}
      """
    Then the response status is 400
    And the response is a problem document

  Scenario: A blank external id means none
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2031-05-01", "blueScore": 1, "orangeScore": 0, "externalMatchId": "",
       "players": [{"playerName": "{{uid}}-a", "side": "BLUE"}]}
      """
    Then the response status is 201
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2031-05-01", "blueScore": 2, "orangeScore": 0, "externalMatchId": "  ",
       "players": [{"playerName": "{{uid}}-a", "side": "BLUE"}]}
      """
    Then the response status is 201

  Scenario Outline: Player history paging is validated like the match list
    When I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-hist"}
      """
    And I remember the JSON at "$.id" as "pid"
    And I send GET to "/api/v1/players/{{pid}}/matches?<query>"
    Then the response status is 400
    And the response is a problem document

    Examples:
      | query     |
      | page=-1   |
      | size=0    |
      | size=-5   |
