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

  Scenario: The podium of a tournament is entered by hand
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{uid}}-Ana"}
      """
    And I remember the JSON at "$.id" as "ana"
    And I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}} Podium", "formats": ["INDIVIDUAL"]}
      """
    And I remember the JSON at "$.id" as "tid"
    When I send PUT to "/api/v1/tournaments/{{tid}}/placements" with JSON
      """
      {"placements": [{"place": 1, "playerId": {{ana}}}, {"place": 2, "playerId": {{ana}}, "teamName": "x"}]}
      """
    Then the response status is 200
    And the JSON at "$" has 2 items
    When I send GET to "/api/v1/tournaments/{{tid}}/placements"
    Then the response status is 200
    And the JSON at "$[0].place" equals 1

  Scenario: A podium place must be 1, 2 or 3
    Given I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}} BadPlace"}
      """
    And I remember the JSON at "$.id" as "tid"
    When I send PUT to "/api/v1/tournaments/{{tid}}/placements" with JSON
      """
      {"placements": [{"place": 4, "playerId": 1}]}
      """
    Then the response status is 400

  Scenario: A date nobody tracked can be flagged as estimated and replaced by the real one
    Given I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}} Guess", "formats": ["TEAMS"], "heldOn": "2025-03-06", "heldOnEstimated": true}
      """
    And I remember the JSON at "$.id" as "tid"
    Then the JSON at "$.heldOnEstimated" equals true
    When I send PUT to "/api/v1/tournaments/{{tid}}" with JSON
      """
      {"name": "{{uid}} Guess", "formats": ["TEAMS"], "heldOn": "2025-03-13"}
      """
    Then the JSON at "$.heldOn" equals "2025-03-13"
    And the JSON at "$.heldOnEstimated" equals false

  Scenario: Bracket type and summary are stored
    When I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}} Bracket", "formats": ["TEAMS"], "challongeUrl": "https://challonge.com/{{uid}}",
       "bracketType": "double_elimination", "summary": "Final went to overtime"}
      """
    Then the response status is 201
    And the JSON at "$.bracketType" equals "DOUBLE_ELIMINATION"
    And the JSON at "$.summary" equals "Final went to overtime"

  Scenario: Unknown bracket type is rejected
    When I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}} BadBracket", "bracketType": "LADDER"}
      """
    Then the response status is 400

  Scenario: The Challonge link must be an https challonge.com address
    When I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}} BadLink", "challongeUrl": "http://example.com/x"}
      """
    Then the response status is 400
    When I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}} SubLink", "challongeUrl": "https://copa.challonge.com/{{uid}}"}
      """
    Then the response status is 201

  Scenario: The logo can be an uploaded asset, and not both logo forms at once
    Given I upload a png file to "/api/v1/assets"
    And I remember the JSON at "$.id" as "aid"
    When I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}} AssetLogo", "logoAssetId": {{aid}}}
      """
    Then the response status is 201
    And the JSON at "$.logoAssetId" exists
    And the JSON at "$.logoUrl" exists
    When I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}} BothLogos", "logoAssetId": {{aid}}, "logoUrl": "https://example.com/{{uid}}.png"}
      """
    Then the response status is 400
    When I send POST to "/api/v1/tournaments" with JSON
      """
      {"name": "{{uid}} GhostLogo", "logoAssetId": 999999999}
      """
    Then the response status is 400
