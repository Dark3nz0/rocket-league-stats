@BR-PERIODS
Feature: Week, quarter and year views with differences
  Every metric can be read per week, quarter or year, with the change versus the previous period played.

  Scenario: Weekly statistics with change versus the previous week
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2005-01-06", "blueScore": 2, "orangeScore": 0, "players": [{"playerName": "{{run}}-pa", "side": "BLUE"}, {"playerName": "{{run}}-pb", "side": "ORANGE"}]}
      """
    And I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2005-01-13", "blueScore": 0, "orangeScore": 1, "players": [{"playerName": "{{run}}-pa", "side": "BLUE"}, {"playerName": "{{run}}-pb", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/stats/players/periods?type=WEEK"
    Then the response status is 200
    And the JSON at "$[?(@.name=='{{run}}-pa' & @.period_start=='2005-01-03')].wins" equals 1
    And the JSON at "$[?(@.name=='{{run}}-pa' & @.period_start=='2005-01-10')].wins" equals 0
    And the JSON at "$[?(@.name=='{{run}}-pa' & @.period_start=='2005-01-10')].wins_delta" equals -1
    And the JSON at "$[?(@.name=='{{run}}-pa' & @.period_start=='2005-01-10')].losses_delta" equals 1

  Scenario: Yearly and quarterly statistics
    When I send GET to "/api/v1/stats/players/periods?type=YEAR"
    Then the JSON at "$[?(@.name=='{{run}}-pa' & @.period_start=='2005-01-01')].matches_played" equals 2
    When I send GET to "/api/v1/stats/players/periods?type=QUARTER"
    Then the JSON at "$[?(@.name=='{{run}}-pa' & @.period_start=='2005-01-01')].matches_played" equals 2

  Scenario: Teams have the same period views
    When I send GET to "/api/v1/stats/teams/periods?type=WEEK"
    Then the response status is 200

  Scenario: Unknown period type
    When I send GET to "/api/v1/stats/players/periods?type=DECADE"
    Then the response status is 400
