@BR-ASSETS
Feature: Images are referenced, not stored in the database
  An image is an asset: a provider (local folder, external URL, object storage) and a key.
  Clients only ever deal with asset ids and links.

  Scenario: Register an external image link
    When I send POST to "/api/v1/assets/url" with JSON
      """
      {"url": "https://example.com/{{run}}/a.png"}
      """
    Then the response status is 200
    And the JSON at "$.provider" equals "URL"
    And the JSON at "$.url" equals "https://example.com/{{run}}/a.png"

  Scenario: The same link is the same asset
    Given I send POST to "/api/v1/assets/url" with JSON
      """
      {"url": "https://example.com/{{run}}/b.png"}
      """
    And I remember the JSON at "$.id" as "assetId"
    When I send POST to "/api/v1/assets/url" with JSON
      """
      {"url": "https://example.com/{{run}}/b.png"}
      """
    Then the JSON at "$.id" equals {{assetId}}
    When I send GET to "/api/v1/assets/{{assetId}}"
    Then the response status is 200
    When I send GET to "/api/v1/assets/{{assetId}}/content"
    Then the response status is 302
    And the response header "Location" is present

  Scenario: Only http(s) links are accepted
    When I send POST to "/api/v1/assets/url" with JSON
      """
      {"url": "ftp://example.com/x.png"}
      """
    Then the response status is 400

  Scenario: A match screenshot given as a link is exposed as a link
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2001-05-01", "blueScore": 1, "orangeScore": 0, "imageUrl": "https://example.com/{{run}}/m.png",
       "players": [{"playerName": "{{run}}-img", "side": "BLUE"}]}
      """
    Then the response status is 201
    And the JSON at "$.imageUrl" equals "https://example.com/{{run}}/m.png"
    And the JSON at "$.imageAssetId" exists
