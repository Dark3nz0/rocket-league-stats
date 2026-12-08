@BR-AUDIT
Feature: Audit log
  Every write to a core table is recorded by the application with who and where. Read at /api/v1/admin/audit.

  Scenario: A new team name is logged as INSERT and a date change as UPDATE with the actor
    Given I set the request header "X-Actor" to "{{uid}}-ana"
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2012-01-05", "blueTeamName": "{{uid}}-Aud", "orangeTeamName": "{{uid}}-Auo", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-a1", "side": "BLUE"}, {"playerName": "{{uid}}-a2", "side": "ORANGE"}]}
      """
    And I send GET to "/api/v1/teams"
    And I remember the JSON at "$[?(@.name=='{{uid}}-Aud')].id" as "teamId"
    And I send GET to "/api/v1/teams/{{teamId}}/names"
    And I remember the JSON at "$[0].id" as "nameId"
    When I send PUT to "/api/v1/teams/{{teamId}}/names/{{nameId}}" with JSON
      """
      {"validTo": "2012-06-01"}
      """
    Then the response status is 204
    When I send GET to "/api/v1/admin/audit?table=team_names&rowPk={{nameId}}"
    Then the JSON at "$" has 2 items
    And the JSON at "$[0].action" equals "INSERT"
    And the JSON at "$[0].oldData" is null
    And the JSON at "$[1].action" equals "UPDATE"
    And the JSON at "$[1].changedBy" equals "{{uid}}-ana"
    And the JSON at "$[1].changedFrom" exists
    And the JSON at "$[1].oldData" exists
    And the JSON at "$[1].newData" exists

  Scenario: Without X-Actor the change is still logged, with no actor
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-anon"}
      """
    And I remember the JSON at "$.id" as "pid"
    When I send GET to "/api/v1/admin/audit?table=players&rowPk={{pid}}"
    Then the JSON at "$" has 1 items
    And the JSON at "$[0].action" equals "INSERT"
    And the JSON at "$[0].changedBy" is null
    And the JSON at "$[0].changedFrom" exists

  Scenario: A match logs its match row and one row per player stat, keyed with the side
    Given I set the request header "X-Actor" to "{{uid}}-bea"
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2012-01-12", "blueScore": 2, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-b1", "side": "BLUE"}, {"playerName": "{{uid}}-b2", "side": "ORANGE"},
                   {"playerName": "{{uid}}-b3", "side": "ORANGE"}]}
      """
    And I remember the JSON at "$.id" as "matchId"
    When I send GET to "/api/v1/admin/audit?table=matches&rowPk={{matchId}}"
    Then the JSON at "$" has 1 items
    And the JSON at "$[0].changedBy" equals "{{uid}}-bea"
    When I send GET to "/api/v1/admin/audit?table=match_player_stats&changedBy={{uid}}-bea"
    Then the JSON at "$" has 3 items
    And the JSON at "$[?(@.action=='INSERT')]" has 3 items

  Scenario: A rename logs only the rows that changed
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2012-02-02", "blueTeamName": "{{uid}}-Rn", "orangeTeamName": "{{uid}}-Rno", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-r1", "side": "BLUE"}, {"playerName": "{{uid}}-r2", "side": "ORANGE"}]}
      """
    And I send GET to "/api/v1/teams"
    And I remember the JSON at "$[?(@.name=='{{uid}}-Rn')].id" as "teamId"
    And I set the request header "X-Actor" to "{{uid}}-cy"
    When I send POST to "/api/v1/teams/{{teamId}}/rename" with JSON
      """
      {"name": "{{uid}}-Rn2", "effectiveFrom": "2012-03-01"}
      """
    Then the response status is 204
    When I send GET to "/api/v1/admin/audit?table=team_names&changedBy={{uid}}-cy"
    Then the JSON at "$" has 2 items
    And the JSON at "$[?(@.action=='UPDATE')]" has 1 items
    And the JSON at "$[?(@.action=='INSERT')]" has 1 items

  Scenario: A request that fails leaves nothing in the audit log
    Given I set the request header "X-Actor" to "{{uid}}-dan"
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2012-03-03", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-d1", "side": "BLUE"}, {"playerName": "{{uid}}-d1", "side": "ORANGE"}]}
      """
    Then the response status is 400
    When I send GET to "/api/v1/admin/audit?changedBy={{uid}}-dan"
    Then the JSON at "$" has 0 items

  Scenario: Podium changes are logged per row, and a rejected podium is not
    Given I set the request header "X-Actor" to "{{uid}}-eva"
    And I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-ev1"}
      """
    And I remember the JSON at "$.id" as "pid"
    And I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}}-Cup", "formats": ["INDIVIDUAL"], "heldOn": "2012-04-01"}
      """
    And I remember the JSON at "$.id" as "tid"
    When I send PUT to "/api/v1/tournaments/{{tid}}/placements" with JSON
      """
      {"placements": [{"place": 5, "playerId": {{pid}}}]}
      """
    Then the response status is 400
    When I send GET to "/api/v1/admin/audit?table=tournament_placements&changedBy={{uid}}-eva"
    Then the JSON at "$" has 0 items
    When I send PUT to "/api/v1/tournaments/{{tid}}/placements" with JSON
      """
      {"placements": [{"place": 1, "playerId": {{pid}}}]}
      """
    Then the response status is 200
    When I send GET to "/api/v1/admin/audit?table=tournament_placements&changedBy={{uid}}-eva"
    Then the JSON at "$" has 1 items
    When I send GET to "/api/v1/admin/audit?table=tournaments&changedBy={{uid}}-eva"
    Then the JSON at "$[?(@.action=='INSERT')]" has 1 items
