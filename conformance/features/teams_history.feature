@BR-TEAMS
Feature: Teams, names and logos over time
  A team is an identity. Names and logos have validity dates; a team may have no name yet.

  Scenario: Without a team name the roster identifies the team
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2003-01-09", "blueScore": 2, "orangeScore": 1,
       "players": [{"playerName": "{{run}}-t1a", "side": "BLUE"}, {"playerName": "{{run}}-t1b", "side": "BLUE"},
                   {"playerName": "{{run}}-t1c", "side": "ORANGE"}, {"playerName": "{{run}}-t1d", "side": "ORANGE"}]}
      """
    And the JSON at "$.blueTeam" equals "{{run}}-t1a / {{run}}-t1b"
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2003-01-16", "blueScore": 0, "orangeScore": 1,
       "players": [{"playerName": "{{run}}-t1a", "side": "BLUE"}, {"playerName": "{{run}}-t1b", "side": "BLUE"},
                   {"playerName": "{{run}}-t1c", "side": "ORANGE"}, {"playerName": "{{run}}-t1d", "side": "ORANGE"}]}
      """
    Then the JSON at "$.blueTeam" equals "{{run}}-t1a / {{run}}-t1b"
    When I send GET to "/api/v1/teams"
    Then the JSON at "$[?(@.name=='{{run}}-t1a / {{run}}-t1b')]" has 1 items
    And the JSON at "$[?(@.name=='{{run}}-t1a / {{run}}-t1b')].hasName" equals false

  Scenario: Renaming keeps history and old matches keep the old name
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2003-01-23", "blueTeamName": "{{run}}-Alpha", "orangeTeamName": "{{run}}-Beta", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-t2a", "side": "BLUE"}, {"playerName": "{{run}}-t2b", "side": "ORANGE"}]}
      """
    And I remember the JSON at "$.id" as "firstMatch"
    And I send GET to "/api/v1/teams"
    And I remember the JSON at "$[?(@.name=='{{run}}-Alpha')].id" as "alphaId"
    When I send POST to "/api/v1/teams/{{alphaId}}/rename" with JSON
      """
      {"name": "{{run}}-Alpha2", "effectiveFrom": "2003-02-01"}
      """
    Then the response status is 204
    When I send GET to "/api/v1/teams/{{alphaId}}/names"
    Then the JSON at "$" has 2 items
    And the JSON at "$[1].name" equals "{{run}}-Alpha2"
    And the JSON at "$[1].validFrom" equals "2003-02-01"
    And the JSON at "$[0].validTo" equals "2003-02-01"
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2003-03-06", "blueTeamName": "{{run}}-Alpha2", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-t2a", "side": "BLUE"}, {"playerName": "{{run}}-t2c", "side": "ORANGE"}]}
      """
    Then the JSON at "$.blueTeam" equals "{{run}}-Alpha2"
    When I send GET to "/api/v1/matches/{{firstMatch}}"
    Then the JSON at "$.blueTeam" equals "{{run}}-Alpha"
    When I send GET to "/api/v1/teams"
    Then the JSON at "$[?(@.name=='{{run}}-Alpha2')].id" equals {{alphaId}}

  Scenario: A team keeps several logos over time and periods cannot overlap
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2003-03-13", "blueTeamName": "{{run}}-Gamma", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-t3a", "side": "BLUE"}, {"playerName": "{{run}}-t3b", "side": "ORANGE"}]}
      """
    And I send GET to "/api/v1/teams"
    And I remember the JSON at "$[?(@.name=='{{run}}-Gamma')].id" as "gammaId"
    When I send GET to "/api/v1/teams/logo-gaps"
    Then the JSON at "$[?(@.name=='{{run}}-Gamma' & @.missingKind=='LOGO')]" exists
    And the JSON at "$[?(@.name=='{{run}}-Gamma' & @.missingKind=='SCENE')]" exists
    When I send POST to "/api/v1/teams/{{gammaId}}/logos" with JSON
      """
      {"kind": "LOGO", "imageUrl": "https://example.com/{{run}}/g1.png", "validFrom": "2003-01-01"}
      """
    Then the response status is 201
    When I send POST to "/api/v1/teams/{{gammaId}}/logos" with JSON
      """
      {"kind": "SCENE", "imageUrl": "https://example.com/{{run}}/s1.png", "validFrom": "2003-01-01"}
      """
    Then the response status is 201
    When I send POST to "/api/v1/teams/{{gammaId}}/logos" with JSON
      """
      {"kind": "LOGO", "imageUrl": "https://example.com/{{run}}/g2.png", "validFrom": "2003-03-01"}
      """
    Then the response status is 201
    When I send GET to "/api/v1/teams/{{gammaId}}/logos"
    Then the JSON at "$" has 3 items
    And the JSON at "$[?(@.kind=='LOGO' & @.validFrom=='2003-01-01')].validTo" equals "2003-03-01"
    When I send POST to "/api/v1/teams/{{gammaId}}/logos" with JSON
      """
      {"kind": "LOGO", "imageUrl": "https://example.com/{{run}}/g3.png", "validFrom": "2003-02-01"}
      """
    Then the response status is 409
    When I send GET to "/api/v1/teams/logo-gaps"
    Then the JSON at "$[?(@.name=='{{run}}-Gamma')]" does not exist

  @BR-TEAM-MEMBERS
  Scenario: Declared members of a team, humans only
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-M1"}
      """
    And I remember the JSON at "$.id" as "p1"
    And I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-Botty", "bot": true}
      """
    And I remember the JSON at "$.id" as "pb"
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2004-01-01", "blueScore": 1, "orangeScore": 0, "blueTeamName": "{{uid}}-Declared",
       "players": [{"playerName": "{{uid}}-M1", "side": "BLUE", "goals": 1, "points": 100},
                   {"playerName": "{{uid}}-M2", "side": "ORANGE", "points": 10}]}
      """
    When I send GET to "/api/v1/teams"
    And I remember the JSON at "$[?(@.name=='{{uid}}-Declared')].id" as "tid"
    And I send PUT to "/api/v1/teams/{{tid}}/members" with JSON
      """
      {"playerIds": [{{p1}}]}
      """
    Then the response status is 204
    When I send GET to "/api/v1/teams/{{tid}}/members"
    Then the JSON at "$" has 1 items
    When I send PUT to "/api/v1/teams/{{tid}}/members" with JSON
      """
      {"playerIds": [{{pb}}]}
      """
    Then the response status is 400

  Scenario: Estimated dates of a name are listed and a real date clears the flag
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2009-01-08", "blueTeamName": "{{run}}-Est", "orangeTeamName": "{{run}}-Eso", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-e1", "side": "BLUE"}, {"playerName": "{{run}}-e2", "side": "ORANGE"}]}
      """
    And I send GET to "/api/v1/teams"
    And I remember the JSON at "$[?(@.name=='{{run}}-Est')].id" as "estId"
    And I send POST to "/api/v1/teams/{{estId}}/rename" with JSON
      """
      {"name": "{{run}}-Est2", "effectiveFrom": "2009-02-01"}
      """
    And I send GET to "/api/v1/teams/{{estId}}/names"
    And I remember the JSON at "$[0].id" as "nameId"
    And the JSON at "$[0].datesEstimated" equals false
    When I send PUT to "/api/v1/teams/{{estId}}/names/{{nameId}}" with JSON
      """
      {"validTo": "2009-02-01", "datesEstimated": true}
      """
    Then the response status is 204
    When I send GET to "/api/v1/estimated-dates"
    Then the JSON at "$[?(@.type=='TEAM_NAME' & @.label=='{{run}}-Est')]" exists
    When I send PUT to "/api/v1/teams/{{estId}}/names/{{nameId}}" with JSON
      """
      {"validTo": "2009-02-01"}
      """
    Then the response status is 204
    When I send GET to "/api/v1/teams/{{estId}}/names"
    Then the JSON at "$[0].datesEstimated" equals false
    When I send GET to "/api/v1/estimated-dates"
    Then the JSON at "$[?(@.type=='TEAM_NAME' & @.label=='{{run}}-Est')]" does not exist

  Scenario: Dates must be in order and the name must exist
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2009-01-15", "blueTeamName": "{{run}}-Ord", "orangeTeamName": "{{run}}-Orp", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-o1", "side": "BLUE"}, {"playerName": "{{run}}-o2", "side": "ORANGE"}]}
      """
    And I send GET to "/api/v1/teams"
    And I remember the JSON at "$[?(@.name=='{{run}}-Ord')].id" as "ordId"
    When I send PUT to "/api/v1/teams/{{ordId}}/names/999999999" with JSON
      """
      {"validFrom": "2009-01-01"}
      """
    Then the response status is 404
    When I send GET to "/api/v1/teams/{{ordId}}/names"
    And I remember the JSON at "$[0].id" as "ordName"
    And I send PUT to "/api/v1/teams/{{ordId}}/names/{{ordName}}" with JSON
      """
      {"validFrom": "2009-03-01", "validTo": "2009-02-01"}
      """
    Then the response status is 400

  Scenario: The name changes on the effective day, not the day before
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2013-01-31", "blueTeamName": "{{uid}}-Bd1", "orangeTeamName": "{{uid}}-Bdo", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-bd1", "side": "BLUE"}, {"playerName": "{{uid}}-bd2", "side": "ORANGE"}]}
      """
    And I remember the JSON at "$.id" as "before"
    And I send GET to "/api/v1/teams"
    And I remember the JSON at "$[?(@.name=='{{uid}}-Bd1')].id" as "teamId"
    And I send POST to "/api/v1/teams/{{teamId}}/rename" with JSON
      """
      {"name": "{{uid}}-Bd2", "effectiveFrom": "2013-02-01"}
      """
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2013-02-01", "blueTeamName": "{{uid}}-Bd2", "orangeTeamName": "{{uid}}-Bdo", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-bd1", "side": "BLUE"}, {"playerName": "{{uid}}-bd2", "side": "ORANGE"}]}
      """
    Then the JSON at "$.blueTeam" equals "{{uid}}-Bd2"
    When I send GET to "/api/v1/matches/{{before}}"
    Then the JSON at "$.blueTeam" equals "{{uid}}-Bd1"

  Scenario: Moving one name's end date into the next name's period is rejected
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2013-03-01", "blueTeamName": "{{uid}}-Ov1", "orangeTeamName": "{{uid}}-Ovo", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-ov1", "side": "BLUE"}, {"playerName": "{{uid}}-ov2", "side": "ORANGE"}]}
      """
    And I send GET to "/api/v1/teams"
    And I remember the JSON at "$[?(@.name=='{{uid}}-Ov1')].id" as "teamId"
    And I send POST to "/api/v1/teams/{{teamId}}/rename" with JSON
      """
      {"name": "{{uid}}-Ov2", "effectiveFrom": "2013-04-01"}
      """
    And I send GET to "/api/v1/teams/{{teamId}}/names"
    And I remember the JSON at "$[0].id" as "firstName"
    When I send PUT to "/api/v1/teams/{{teamId}}/names/{{firstName}}" with JSON
      """
      {"validTo": "2013-05-01"}
      """
    Then the response status is 409
    When I send GET to "/api/v1/teams/{{teamId}}/names"
    Then the JSON at "$[0].validTo" equals "2013-04-01"

  Scenario: A rename before the first name's start is rejected
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2013-06-01", "blueTeamName": "{{uid}}-Rb1", "orangeTeamName": "{{uid}}-Rbo", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-rb1", "side": "BLUE"}, {"playerName": "{{uid}}-rb2", "side": "ORANGE"}]}
      """
    And I send GET to "/api/v1/teams"
    And I remember the JSON at "$[?(@.name=='{{uid}}-Rb1')].id" as "teamId"
    And I send POST to "/api/v1/teams/{{teamId}}/rename" with JSON
      """
      {"name": "{{uid}}-Rb2", "effectiveFrom": "2013-07-01"}
      """
    When I send POST to "/api/v1/teams/{{teamId}}/rename" with JSON
      """
      {"name": "{{uid}}-Rb3", "effectiveFrom": "2013-06-15"}
      """
    Then the response status is 409
    When I send GET to "/api/v1/teams/{{teamId}}/names"
    Then the JSON at "$" has 2 items
