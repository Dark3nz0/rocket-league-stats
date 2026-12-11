@BR-HEALTH
Feature: Health
  Orchestrators and compose ask the service whether it is alive and whether it can serve. No login, no internal details.

  Scenario: The service is up
    When I send GET to "/actuator/health"
    Then the response status is 200
    And the JSON at "$.status" equals "UP"
    And the JSON at "$.components" does not exist

  Scenario: Liveness and readiness are separate answers
    When I send GET to "/actuator/health/liveness"
    Then the response status is 200
    And the JSON at "$.status" equals "UP"
    When I send GET to "/actuator/health/readiness"
    Then the response status is 200
    And the JSON at "$.status" equals "UP"
