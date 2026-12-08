@BR-DRAFTS
Feature: Capture drafts
  A stored screenshot is kept as a persistent draft until a person confirms it as a match or discards it.
  Chat bots and the mobile page use this so they can restart without losing work. These scenarios run with
  the default settings (STORE_ONLY), so the match body is typed in; with a reader configured it is pre-filled.

  Scenario: A screenshot becomes a pending draft
    When I upload a png file to "/api/v1/matches/screenshot"
    Then the response status is 200
    And the JSON at "$.draftId" exists
    And the JSON at "$.duplicate" equals false
    And I remember the JSON at "$.draftId" as "did"
    When I send GET to "/api/v1/matches/drafts/{{did}}"
    Then the response status is 200
    And the JSON at "$.status" equals "PENDING"
    And the JSON at "$.source" equals "SCREENSHOT"
    And the JSON at "$.imageUrl" exists
    And the JSON at "$.payload" is null

  Scenario: The same chat message is never stored twice
    Given I upload a png file to "/api/v1/matches/screenshot?externalRef=discord:{{uid}}&source=DISCORD"
    And I remember the JSON at "$.draftId" as "did"
    And the JSON at "$.duplicate" equals false
    When I upload a png file to "/api/v1/matches/screenshot?externalRef=discord:{{uid}}&source=DISCORD"
    Then the response status is 200
    And the JSON at "$.duplicate" equals true
    And the JSON at "$.draftId" exists
    When I send GET to "/api/v1/matches/drafts/{{did}}"
    Then the JSON at "$.source" equals "DISCORD"
    And the JSON at "$.externalRef" equals "discord:{{uid}}"

  Scenario: An unknown capture source is rejected
    When I upload a png file to "/api/v1/matches/screenshot?source=FAX"
    Then the response status is 400

  Scenario: A draft is corrected, confirmed and becomes a match once
    Given I upload a png file to "/api/v1/matches/screenshot?externalRef=discord:c{{uid}}&source=DISCORD&playedOn={{day}}"
    And I remember the JSON at "$.draftId" as "did"
    When I send PUT to "/api/v1/matches/drafts/{{did}}" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 3, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-d1", "side": "BLUE", "goals": 3}, {"playerName": "{{uid}}-d2", "side": "ORANGE", "goals": 1}]}
      """
    Then the response status is 200
    And the JSON at "$.status" equals "OCR_READY"
    When I send POST to "/api/v1/matches/drafts/{{did}}/confirm" with JSON
      """
      {}
      """
    Then the response status is 200
    And the JSON at "$.status" equals "COMPLETED"
    And the JSON at "$.resultingMatchId" exists
    And I remember the JSON at "$.resultingMatchId" as "mid"
    When I send GET to "/api/v1/matches/{{mid}}"
    Then the JSON at "$.ingestionSource" equals "DISCORD"
    And the JSON at "$.imageUrl" exists
    When I send POST to "/api/v1/matches/drafts/{{did}}/confirm" with JSON
      """
      {}
      """
    Then the response status is 409

  Scenario: Confirming a draft with no match data is rejected
    Given I upload a png file to "/api/v1/matches/screenshot"
    And I remember the JSON at "$.draftId" as "did"
    When I send POST to "/api/v1/matches/drafts/{{did}}/confirm" with JSON
      """
      {}
      """
    Then the response status is 400

  Scenario: A draft can be discarded and then not confirmed
    Given I upload a png file to "/api/v1/matches/screenshot"
    And I remember the JSON at "$.draftId" as "did"
    When I send POST to "/api/v1/matches/drafts/{{did}}/discard" with JSON
      """
      {}
      """
    Then the response status is 200
    And the JSON at "$.status" equals "DISCARDED"
    When I send PUT to "/api/v1/matches/drafts/{{did}}" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 1, "orangeScore": 0, "players": [{"playerName": "{{uid}}-x", "side": "BLUE"}, {"playerName": "{{uid}}-y", "side": "ORANGE"}]}
      """
    Then the response status is 409

  Scenario: Drafts can be listed by status
    Given I upload a png file to "/api/v1/matches/screenshot"
    When I send GET to "/api/v1/matches/drafts?status=PENDING"
    Then the response status is 200
    And the JSON at "$[0].status" equals "PENDING"
    When I send GET to "/api/v1/matches/drafts/999999999"
    Then the response status is 404
