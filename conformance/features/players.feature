@BR-PLAYER
Feature: Players
  People who play. Names are unique ignoring case and surrounding spaces.

  Scenario: Create a player
    When I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{run}}-Ana"}
      """
    Then the response status is 201
    And the JSON at "$.name" equals "{{run}}-Ana"
    And the JSON at "$.active" equals true

  Scenario: A name that differs only by case is a duplicate
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{run}}-Bob"}
      """
    When I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{run}}-BOB"}
      """
    Then the response status is 409

  Scenario: A blank name is rejected
    When I send POST to "/api/v1/players" with JSON
      """
      {"name": "   "}
      """
    Then the response status is 400

  Scenario: Created players are listed
    Given I send POST to "/api/v1/players" with JSON
      """
      {"name": "{{run}}-Cy"}
      """
    When I send GET to "/api/v1/players"
    Then the response status is 200
    And the JSON at "$[?(@.name=='{{run}}-Cy')]" exists
