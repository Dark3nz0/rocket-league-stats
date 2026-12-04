@BR-TOURNAMENT
Feature: Side tournaments
  One-day fun tournaments are tracked for the record only: name, formats, Challonge link, rules. No stats.

  Scenario: Create and read a tournament with two formats
    When I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}} Copa", "formats": ["pairs", "individual"], "challongeUrl": "https://challonge.com/{{uid}}",
       "organizer": "Fabri", "rules": "Soccar\n2 vs 2", "logoUrl": "https://example.com/{{uid}}.png"}
      """
    Then the response status is 201
    And the JSON at "$.formats" has 2 items
    And the JSON at "$.organizer" equals "Fabri"
    And I remember the JSON at "$.id" as "tid"
    When I send GET to "/api/v1/tournaments/{{tid}}"
    Then the response status is 200
    And the JSON at "$.logoUrl" exists

  Scenario: Duplicate names are rejected
    Given I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}} Dup", "formats": ["TEAMS"]}
      """
    When I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}} dup", "formats": ["TEAMS"]}
      """
    Then the response status is 409

  Scenario: Unknown format is rejected
    When I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}} Bad", "formats": ["SOLO"]}
      """
    Then the response status is 400
