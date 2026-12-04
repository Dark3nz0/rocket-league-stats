@BR-PLAYER-LOGO
Feature: Player logos
  A player has a representative logo that can change over time; the previous one is closed, not deleted.

  Scenario: A new logo closes the previous one
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-Logoed"}
      """
    And I remember the JSON at "$.id" as "pid"
    When I send POST to "/api/v1/players/{{pid}}/logos" with JSON
      """
      {"imageUrl": "https://example.com/{{uid}}-a.png", "validFrom": "2026-01-01"}
      """
    Then the response status is 201
    When I send POST to "/api/v1/players/{{pid}}/logos" with JSON
      """
      {"imageUrl": "https://example.com/{{uid}}-b.png", "validFrom": "2026-06-01"}
      """
    Then the response status is 201
    When I send GET to "/api/v1/players/{{pid}}/logos"
    Then the JSON at "$" has 2 items
    And the JSON at "$[0].validTo" equals "2026-06-01"
    And the JSON at "$[1].validTo" is null

  Scenario: A logo needs an asset or a link
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-NoImage"}
      """
    And I remember the JSON at "$.id" as "pid"
    When I send POST to "/api/v1/players/{{pid}}/logos" with JSON
      """
      {"validFrom": "2026-01-01"}
      """
    Then the response status is 400
