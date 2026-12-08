@BR-SESSIONS
Feature: Nightly recap and head to head
  What the old stored procedures answered, now plain views behind the API: the summary of one night, its best and worst
  player, rivalries between two teams or two players, and the current championship streaks.

  Background:  # the night 2010-05-06 is shared by reruns, so night-wide numbers are asserted as 'at least'; uid-scoped ones exactly
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2010-05-06", "blueTeamName": "{{uid}}-SA", "orangeTeamName": "{{uid}}-SB", "blueScore": 2, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-a", "side": "BLUE", "goals": 2, "mvp": true}, {"playerName": "{{uid}}-b", "side": "BLUE"},
                   {"playerName": "{{uid}}-c", "side": "ORANGE"}, {"playerName": "{{uid}}-d", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2010-05-06", "blueTeamName": "{{uid}}-SA", "orangeTeamName": "{{uid}}-SB", "blueScore": 1, "orangeScore": 3,
       "players": [{"playerName": "{{uid}}-a", "side": "BLUE", "goals": 1}, {"playerName": "{{uid}}-b", "side": "BLUE"},
                   {"playerName": "{{uid}}-c", "side": "ORANGE", "goals": 3, "mvp": true}, {"playerName": "{{uid}}-d", "side": "ORANGE"}]}
      """

  Scenario: The recap of a night summarizes matches, roscas, best and worst
    When I send GET to "/api/v1/sessions/2010-05-06"
    Then the response status is 200
    And the JSON at "$.summary.matches" is at least 2
    And the JSON at "$.summary.roscas" is at least 1
    And the JSON at "$.players[?(@.name=='{{uid}}-c')].wins" equals 1
    And the JSON at "$.players[?(@.name=='{{uid}}-c')].mvps" equals 1
    And the JSON at "$.best.wins" is at least 1
    And the JSON at "$.worst.losses" is at least 1
    And the JSON at "$.teams[?(@.name=='{{uid}}-SA')].wins" equals 1

  Scenario: Nights are listed and an empty night is not found
    When I send GET to "/api/v1/sessions?from=2010-05-01&to=2010-05-31"
    Then the response status is 200
    And the JSON at "$[?(@.date=='2010-05-06')].matches" is at least 2
    When I send GET to "/api/v1/sessions/1999-01-01"
    Then the response status is 404
    When I send GET to "/api/v1/sessions/2010-05-06?bots=EVERYONE"
    Then the response status is 400

  Scenario: Two teams face each other
    Given I send GET to "/api/v1/teams"
    And I remember the JSON at "$[?(@.name=='{{uid}}-SA')].id" as "sa"
    And I remember the JSON at "$[?(@.name=='{{uid}}-SB')].id" as "sb"
    When I send GET to "/api/v1/stats/head-to-head/teams?team1={{sa}}&team2={{sb}}"
    Then the response status is 200
    And the JSON at "$.matches" equals 2
    And the JSON at "$.firstWins" equals 1
    And the JSON at "$.secondWins" equals 1
    And the JSON at "$.firstGoals" equals 3
    And the JSON at "$.secondGoals" equals 3
    And the JSON at "$.secondRoscas" equals 1

  Scenario: Two players on opposite sides face each other
    Given I send GET to "/api/v1/players"
    And I remember the JSON at "$[?(@.name=='{{uid}}-a')].id" as "pa"
    And I remember the JSON at "$[?(@.name=='{{uid}}-d')].id" as "pd"
    When I send GET to "/api/v1/stats/head-to-head/players?player1={{pa}}&player2={{pd}}"
    Then the JSON at "$.matches" equals 2
    And the JSON at "$.firstWins" equals 1
    And the JSON at "$.secondWins" equals 1
    When I send GET to "/api/v1/stats/head-to-head/players?player1={{pa}}&player2={{pa}}"
    Then the JSON at "$.matches" equals 0

  Scenario: Current championship streaks are listed
    When I send GET to "/api/v1/stats/players/streaks"
    Then the response status is 200
