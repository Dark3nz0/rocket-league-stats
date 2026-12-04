@BR-SKILLS
Feature: Player skills
  Players are graded 0 to 5 on nine skills. Grades are kept as history; the latest one is the current grade.

  Scenario: The nine skills exist
    When I send GET to "/api/v1/skills"
    Then the response status is 200
    And the JSON at "$" has 9 items
    And the JSON at "$[?(@.code=='FUNDAMENTOS')].name" equals "Fundamentos"
    And the JSON at "$[?(@.code=='VENDEPATRIOTISMO')]" exists

  Scenario: Grade a player and read the current grades
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-Skilled"}
      """
    And I remember the JSON at "$.id" as "pid"
    When I send PUT to "/api/v1/players/{{pid}}/skills" with JSON
      """
      {"ratedOn": "2026-01-10", "ratings": {"VUELO": 3, "DEFENSA": 4}}
      """
    Then the response status is 204
    When I send GET to "/api/v1/players/{{pid}}/skills"
    Then the JSON at "$[?(@.skill=='VUELO')].rating" equals 3
    And the JSON at "$[?(@.skill=='DEFENSA')].rating" equals 4

  Scenario: A later grade becomes current and the old one stays in history
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-Improver"}
      """
    And I remember the JSON at "$.id" as "pid"
    When I send PUT to "/api/v1/players/{{pid}}/skills" with JSON
      """
      {"ratedOn": "2026-01-10", "ratings": {"PRECISION": 2}}
      """
    And I send PUT to "/api/v1/players/{{pid}}/skills" with JSON
      """
      {"ratedOn": "2026-06-10", "ratings": {"PRECISION": 4}}
      """
    And I send GET to "/api/v1/players/{{pid}}/skills"
    Then the JSON at "$[?(@.skill=='PRECISION')].rating" equals 4
    When I send GET to "/api/v1/players/{{pid}}/skills?history=true"
    Then the JSON at "$" has 2 items

  Scenario: Grades outside 0 to 5 and unknown skills are rejected
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-Strict"}
      """
    And I remember the JSON at "$.id" as "pid"
    When I send PUT to "/api/v1/players/{{pid}}/skills" with JSON
      """
      {"ratedOn": "2026-01-10", "ratings": {"VUELO": 6}}
      """
    Then the response status is 400
    When I send PUT to "/api/v1/players/{{pid}}/skills" with JSON
      """
      {"ratedOn": "2026-01-10", "ratings": {"TELEPATIA": 3}}
      """
    Then the response status is 400
