@BR-BOTS
Feature: Bots
  Bots are tracked as individuals but are not members of any team: {A, B, bot X} is the same team as {A, B, bot Y}.

  Scenario: A bot keeps its own stats and does not appear in the team
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2008-02-07", "blueScore": 4, "orangeScore": 1,
       "players": [
         {"playerName": "{{run}}-h1", "side": "BLUE", "points": 300, "saves": 1},
         {"playerName": "{{run}}-h2", "side": "BLUE", "points": 200, "saves": 2},
         {"playerName": "{{run}}-botX", "side": "BLUE", "bot": true, "points": 400, "goals": 3, "saves": 10},
         {"playerName": "{{run}}-h3", "side": "ORANGE", "points": 100}
       ]}
      """
    Then the response status is 201
    And the JSON at "$.blueTeam" equals "{{run}}-h1 / {{run}}-h2"
    And the JSON at "$.players[?(@.name=='{{run}}-botX')].bot" equals true
    And the JSON at "$.players[?(@.name=='{{run}}-h1')].bot" equals false
    When I send GET to "/api/v1/stats/teams"
    Then the JSON at "$[?(@.name=='{{run}}-h1 / {{run}}-h2')].saves" equals 3
    And the JSON at "$[?(@.name=='{{run}}-h1 / {{run}}-h2')].points" equals 500

  Scenario: Leaderboards exclude bots unless asked
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2008-02-14", "blueScore": 2, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-h4", "side": "BLUE", "goals": 1},
                   {"playerName": "{{run}}-botY", "side": "BLUE", "bot": true, "goals": 1},
                   {"playerName": "{{run}}-h5", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/stats/players?from=2008-01-01&to=2008-12-31"
    Then the JSON at "$[?(@.name=='{{run}}-botY')]" does not exist
    And the JSON at "$[?(@.name=='{{run}}-h4')]" exists
    When I send GET to "/api/v1/stats/players?from=2008-01-01&to=2008-12-31&bots=ONLY"
    Then the JSON at "$[?(@.name=='{{run}}-botY')].goals" equals 1
    And the JSON at "$[?(@.name=='{{run}}-h4')]" does not exist
    When I send GET to "/api/v1/stats/players?from=2008-01-01&to=2008-12-31&bots=INCLUDE"
    Then the JSON at "$[?(@.name=='{{run}}-botY')]" exists
    And the JSON at "$[?(@.name=='{{run}}-h4')]" exists
    When I send GET to "/api/v1/stats/players?bots=EVERYONE"
    Then the response status is 400

  Scenario: Playing with a different bot is still the same team
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2008-03-06", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-k1", "side": "BLUE"}, {"playerName": "{{run}}-k2", "side": "BLUE"},
                   {"playerName": "{{run}}-botA", "side": "BLUE", "bot": true}, {"playerName": "{{run}}-k3", "side": "ORANGE"}]}
      """
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2008-03-13", "blueScore": 0, "orangeScore": 1,
       "players": [{"playerName": "{{run}}-k1", "side": "BLUE"}, {"playerName": "{{run}}-k2", "side": "BLUE"},
                   {"playerName": "{{run}}-botB", "side": "BLUE", "bot": true}, {"playerName": "{{run}}-k3", "side": "ORANGE"}]}
      """
    Then the JSON at "$.blueTeam" equals "{{run}}-k1 / {{run}}-k2"
    When I send GET to "/api/v1/teams"
    Then the JSON at "$[?(@.name=='{{run}}-k1 / {{run}}-k2')]" has 1 items

  Scenario: A human cannot be recorded as a bot
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{run}}-person"}
      """
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2008-04-03", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-person", "side": "BLUE", "bot": true}]}
      """
    Then the response status is 400

  Scenario: Bots can be registered up front
    When I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{run}}-botZ", "bot": true}
      """
    Then the response status is 201
    And the JSON at "$.bot" equals true

  Scenario: A bot cannot be the only winner of a final, and never gets a title
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2008-05-01", "finalMatch": true, "blueScore": 3, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-botQ", "side": "BLUE", "bot": true}, {"playerName": "{{run}}-q1", "side": "ORANGE"}]}
      """
    Then the response status is 400

  Scenario: Registered bot names are bots automatically
    Given I send POST to "/api/v1/admin/bots" with JSON
      """
      {"names": ["{{run}}-Tex"]}
      """
    And the response status is 200
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2008-06-05", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-tex", "side": "BLUE", "goals": 1}, {"playerName": "{{run}}-m9", "side": "ORANGE"}]}
      """
    Then the response status is 201
    And the JSON at "$.players[?(@.side=='BLUE')].bot" equals true
    When I send GET to "/api/v1/stats/players?from=2008-06-01&to=2008-06-30"
    Then the JSON at "$[?(@.name=='{{run}}-tex')]" does not exist
    When I send GET to "/api/v1/admin/bots"
    Then the JSON at "$" contains "{{run}}-Tex"

  Scenario: A registered bot name cannot take over an existing human
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{run}}-Real"}
      """
    When I send POST to "/api/v1/admin/bots" with JSON
      """
      {"names": ["{{run}}-real"]}
      """
    Then the response status is 409

  Scenario: A bot can play for both sides of one match, a human cannot
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2008-03-20", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-m1", "side": "BLUE"},
                   {"playerName": "{{run}}-botZ", "side": "BLUE", "bot": true, "goals": 1},
                   {"playerName": "{{run}}-m2", "side": "ORANGE"},
                   {"playerName": "{{run}}-botZ", "side": "ORANGE", "bot": true, "saves": 2}]}
      """
    Then the response status is 201
    When I send GET to "/api/v1/stats/players?from=2008-03-20&to=2008-03-20&bots=ONLY"
    Then the JSON at "$[?(@.name=='{{run}}-botZ')].goals" equals 1
    And the JSON at "$[?(@.name=='{{run}}-botZ')].saves" equals 2
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2008-03-27", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{run}}-m1", "side": "BLUE"}, {"playerName": "{{run}}-m1", "side": "ORANGE"}]}
      """
    Then the response status is 400
