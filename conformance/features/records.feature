@BR-RECORDS
Feature: Records
  Records the system can compute come from the match data. Records it cannot compute (collisions, ping, goal speed...)
  are entered by hand as claims. Every record says which of the two it is.

  Scenario: The record catalogue says what can be derived
    When I send GET to "/api/v1/records"
    Then the response status is 200
    And the JSON at "$[?(@.code=='AS')].source" equals "DERIVED"
    And the JSON at "$[?(@.code=='PRECOZ')].source" equals "NEEDS_DATA"
    And the JSON at "$[?(@.code=='SI_SI_YA_TE_VIMOS')].source" equals "DERIVED"
    And the JSON at "$[?(@.code=='CALIENTE')]" does not exist

  Scenario: A record can have several names
    When I send GET to "/api/v1/records"
    Then the JSON at "$[?(@.code=='SENOR_ROSCAS')].aliases" contains "Caliente"

  Scenario: The filter returns one source only
    When I send GET to "/api/v1/records?source=NEEDS_DATA"
    Then the JSON at "$[?(@.code=='AS')]" does not exist
    And the JSON at "$[?(@.code=='BUMPER')]" exists

  Scenario: A hand-entered claim shows up on its record
    When I send POST to "/api/v1/records/ESTAS_AHI/claims" with JSON
      """
      {"value": 999, "holder": "{{uid}}-someone", "notes": "{{uid}}"}
      """
    Then the response status is 201
    When I send GET to "/api/v1/records?source=NEEDS_DATA"
    Then the JSON at "$[?(@.code=='ESTAS_AHI')].claims[?(@.notes=='{{uid}}')].value" equals 999

  Scenario: A claim needs a value
    When I send POST to "/api/v1/records/ESTAS_AHI/claims" with JSON
      """
      {"holder": "nobody"}
      """
    Then the response status is 400

  Scenario: Unknown record
    When I send POST to "/api/v1/records/NOPE/claims" with JSON
      """
      {"value": 1}
      """
    Then the response status is 404

  Scenario: A player's best match becomes the "As" record
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "2003-03-06", "blueScore": 99, "orangeScore": 0, "mode": "3v3",
       "players": [
         {"playerName": "{{run}}-ace", "side": "BLUE", "goals": 99, "points": 9000},
         {"playerName": "{{run}}-foe", "side": "ORANGE", "saves": 1, "points": 50}
       ]}
      """
    Then the response status is 201
    When I send GET to "/api/v1/records"
    Then the JSON at "$[?(@.code=='AS')].computed[?(@.player=='{{run}}-ace')].value" equals 99

  Scenario: A tie shares the record
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 9, "orangeScore": 0,
       "players": [
         {"playerName": "{{uid}}-tie1", "side": "BLUE", "goals": 99, "points": 9000},
         {"playerName": "{{uid}}-tie2", "side": "BLUE", "goals": 99, "points": 9000},
         {"playerName": "{{uid}}-tie3", "side": "ORANGE"}
       ]}
      """
    When I send GET to "/api/v1/records"
    Then the JSON at "$[?(@.code=='AS')].computed[?(@.player=='{{uid}}-tie1')].value" equals 99
    And the JSON at "$[?(@.code=='AS')].computed[?(@.player=='{{uid}}-tie2')].value" equals 99
    And the JSON at "$[?(@.code=='AS')].computed[?(@.player=='{{uid}}-tie3')]" does not exist

  Scenario: Si si ya te vimos is the lowest number of wins in a night and never zero
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-w", "side": "BLUE"}, {"playerName": "{{uid}}-l", "side": "ORANGE"}]}
      """
    When I send GET to "/api/v1/records"
    Then the JSON at "$[?(@.code=='SI_SI_YA_TE_VIMOS')].computed[?(@.player=='{{uid}}-w')].value" equals 1
    And the JSON at "$[?(@.code=='SI_SI_YA_TE_VIMOS')].computed[?(@.player=='{{uid}}-l')]" does not exist
    And the JSON at "$[?(@.code=='SI_SI_YA_TE_VIMOS')].computed[?(@.value<1)]" does not exist

  Scenario: A claim can be filed under an older name of a record, in any case
    When I send POST to "/api/v1/records/caliente/claims" with JSON
      """
      {"value": 1, "holder": "{{uid}}-old-name"}
      """
    Then the response status is 201
    When I send GET to "/api/v1/records"
    Then the JSON at "$[?(@.code=='SENOR_ROSCAS')].claims[?(@.holder=='{{uid}}-old-name')].value" equals 1
    And the JSON at "$[?(@.code=='CALIENTE')]" does not exist

