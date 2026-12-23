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

  Scenario: A night with one match and an MVP has a best and a worst player
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 3, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-one1", "side": "BLUE", "mvp": true}, {"playerName": "{{uid}}-one2", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/sessions/{{day}}"
    Then the response status is 200
    And the JSON at "$.summary.matches" equals 1
    And the JSON at "$.summary.players" equals 2
    And the JSON at "$.best.name" equals "{{uid}}-one1"
    And the JSON at "$.worst.name" equals "{{uid}}-one2"
    When I send GET to "/api/v1/sessions?from={{day}}&to={{day}}"
    Then the JSON at "$" has 1 items

  Scenario: Without an MVP the night has no best player
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 3, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-nm1", "side": "BLUE"}, {"playerName": "{{uid}}-nm2", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/sessions/{{day}}"
    Then the response status is 200
    And the JSON at "$.best" is null
    And the JSON at "$.worst.name" equals "{{uid}}-nm2"

  Scenario: Players who never faced each other have an empty rivalry
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 3, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-mate1", "side": "BLUE"}, {"playerName": "{{uid}}-mate2", "side": "BLUE"},
                   {"playerName": "{{uid}}-rival", "side": "ORANGE"}]}
      """
    And I send GET to "/api/v1/players"
    And I remember the JSON at "$[?(@.name=='{{uid}}-mate1')].id" as "m1"
    And I remember the JSON at "$[?(@.name=='{{uid}}-mate2')].id" as "m2"
    When I send GET to "/api/v1/stats/head-to-head/players?player1={{m1}}&player2={{m2}}"
    Then the response status is 200
    And the JSON at "$.matches" equals 0

  Scenario: A rivalry needs two known players
    When I send GET to "/api/v1/stats/head-to-head/players?player1=999999999&player2=999999998"
    Then the response status is 404


  Scenario: The night awards come from every match of the night
    Given I send GET to "/api/v1/sessions/1999-01-01"
    Then the response status is 404
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueTeamName": "{{uid}}-Tab", "orangeTeamName": "{{uid}}-Ucd", "blueScore": 2, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-a", "side": "BLUE", "mvp": true}, {"playerName": "{{uid}}-b", "side": "BLUE"}, {"playerName": "{{uid}}-c", "side": "ORANGE"}, {"playerName": "{{uid}}-d", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueTeamName": "{{uid}}-Tab", "orangeTeamName": "{{uid}}-Ucd", "blueScore": 2, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-a", "side": "BLUE", "mvp": true}, {"playerName": "{{uid}}-b", "side": "BLUE"}, {"playerName": "{{uid}}-c", "side": "ORANGE"}, {"playerName": "{{uid}}-d", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueTeamName": "{{uid}}-Tac", "orangeTeamName": "{{uid}}-Ubd", "blueScore": 3, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-a", "side": "BLUE", "mvp": true}, {"playerName": "{{uid}}-c", "side": "BLUE"}, {"playerName": "{{uid}}-b", "side": "ORANGE"}, {"playerName": "{{uid}}-d", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/sessions/{{day}}/awards"
    Then the response status is 200
    And the JSON at "$.matches" equals 3
    And the JSON at "$.bestPlayer.name" equals "{{uid}}-a"
    And the JSON at "$.bestPlayer.wins" equals 3
    And the JSON at "$.bestPartners[0].name" equals "{{uid}}-b"
    And the JSON at "$.bestPartners[0].together" equals 2
    And the JSON at "$.bestPartners[1].name" equals "{{uid}}-c"
    And the JSON at "$.worstPlayer.name" equals "{{uid}}-d"
    And the JSON at "$.worstPartners[0].name" equals "{{uid}}-c"
    And the JSON at "$.worstPartners[0].together" equals 2
    And the JSON at "$.worstPartners[1].name" equals "{{uid}}-b"
    When I send GET to "/api/v1/sessions/{{day}}/awards?exclude={{uid}}-a,{{uid}}-d"
    Then the JSON at "$.bestPlayer.name" equals "{{uid}}-b"
    And the JSON at "$.worstPlayer.name" equals "{{uid}}-c"
    When I send GET to "/api/v1/sessions/1999-01-01/awards"
    Then the response status is 404

  Scenario: Award ties break by goals, then assists, then saves, then shots
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueTeamName": "{{uid}}-Tday", "orangeTeamName": "{{uid}}-Uday", "blueScore": 2, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-a", "side": "BLUE", "assists": 3}, {"playerName": "{{uid}}-b", "side": "BLUE", "assists": 1}, {"playerName": "{{uid}}-c", "side": "ORANGE", "assists": 0}, {"playerName": "{{uid}}-d", "side": "ORANGE", "assists": 2}]}
      """
    When I send GET to "/api/v1/sessions/{{day}}/awards"
    Then the JSON at "$.bestPlayer.name" equals "{{uid}}-a"
    And the JSON at "$.worstPlayer.name" equals "{{uid}}-c"
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day2}}", "blueTeamName": "{{uid}}-Tday2", "orangeTeamName": "{{uid}}-Uday2", "blueScore": 2, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-a", "side": "BLUE", "saves": 1}, {"playerName": "{{uid}}-b", "side": "BLUE", "saves": 4}, {"playerName": "{{uid}}-c", "side": "ORANGE", "saves": 0}, {"playerName": "{{uid}}-d", "side": "ORANGE", "saves": 2}]}
      """
    When I send GET to "/api/v1/sessions/{{day2}}/awards"
    Then the JSON at "$.bestPlayer.name" equals "{{uid}}-b"
    And the JSON at "$.worstPlayer.name" equals "{{uid}}-c"
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day3}}", "blueTeamName": "{{uid}}-Tday3", "orangeTeamName": "{{uid}}-Uday3", "blueScore": 2, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-a", "side": "BLUE", "shots": 5}, {"playerName": "{{uid}}-b", "side": "BLUE", "shots": 2}, {"playerName": "{{uid}}-c", "side": "ORANGE", "shots": 1}, {"playerName": "{{uid}}-d", "side": "ORANGE", "shots": 3}]}
      """
    When I send GET to "/api/v1/sessions/{{day3}}/awards"
    Then the JSON at "$.bestPlayer.name" equals "{{uid}}-a"
    And the JSON at "$.worstPlayer.name" equals "{{uid}}-c"
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueTeamName": "{{uid}}-Tday", "orangeTeamName": "{{uid}}-Uday", "blueScore": 2, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-e", "side": "BLUE", "goals": 1}, {"playerName": "{{uid}}-f", "side": "BLUE", "assists": 9}, {"playerName": "{{uid}}-g", "side": "ORANGE"}, {"playerName": "{{uid}}-h", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/sessions/{{day}}/awards?exclude={{uid}}-a,{{uid}}-b"
    Then the JSON at "$.bestPlayer.name" equals "{{uid}}-e"

  Scenario: A player who only drew is never the worst player of the night
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueTeamName": "{{uid}}-Tx", "orangeTeamName": "{{uid}}-Ux", "blueScore": 1, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-a", "side": "BLUE"}, {"playerName": "{{uid}}-b", "side": "ORANGE"}]}
      """
    Then the response status is 201
    When I send GET to "/api/v1/sessions/{{day}}/awards"
    Then the response status is 200
    And the JSON at "$.worstPlayer" is null
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueTeamName": "{{uid}}-Ty", "orangeTeamName": "{{uid}}-Uy", "blueScore": 2, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-a", "side": "BLUE"}, {"playerName": "{{uid}}-c", "side": "ORANGE"}]}
      """
    And I send GET to "/api/v1/sessions/{{day}}/awards"
    Then the JSON at "$.worstPlayer.name" equals "{{uid}}-c"
