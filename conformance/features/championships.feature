@BR-CHAMPIONSHIPS
Feature: Championships
  Winning the final of a night makes the winners champions. They are listed here; they are created by recording a final.

  Scenario: Champions are listed with their roster
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "finalMatch": true, "blueTeamName": "{{uid}}-Champs", "orangeTeamName": "{{uid}}-Runners", "blueScore": 5, "orangeScore": 2,
       "players": [{"playerName": "{{uid}}-c1", "side": "BLUE"}, {"playerName": "{{uid}}-c2", "side": "BLUE"},
                   {"playerName": "{{uid}}-c3", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/championships?from={{day}}&to={{day}}"
    Then the response status is 200
    And the JSON at "$" has 1 items
    And the JSON at "$[0].team" equals "{{uid}}-Champs"
    And the JSON at "$[0].wonOn" equals "{{day}}"
    And the JSON at "$[0].roster" has 2 items
    And the JSON at "$[0].roster[?(@.name=='{{uid}}-c1')]" exists
    And the JSON at "$[0].roster[?(@.name=='{{uid}}-c3')]" does not exist

  Scenario: A night without a final has no champion
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-n1", "side": "BLUE"}, {"playerName": "{{uid}}-n2", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/championships?from={{day}}&to={{day}}"
    Then the JSON at "$" has 0 items

  Scenario: Bad range
    When I send GET to "/api/v1/championships?from=2020-01-01&to=2019-01-01"
    Then the response status is 400
