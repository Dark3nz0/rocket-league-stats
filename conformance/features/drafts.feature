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

  Scenario: A match is typed first and the photo arrives later
    When I send POST to "/api/v1/matches/drafts" with JSON
      """
      {"externalRef": "discord:p{{uid}}", "source": "DISCORD", "matchDate": "{{day}}",
       "payload": {"playedOn": "{{day}}", "blueScore": 1}}
      """
    Then the response status is 201
    And the JSON at "$.status" equals "OCR_READY"
    And the JSON at "$.imageUrl" is null
    And I remember the JSON at "$.id" as "did"
    When I send PATCH to "/api/v1/matches/drafts/{{did}}" with JSON
      """
      {"orangeScore": 2, "blueLed": true,
       "players": [{"playerName": "{{uid}}-p1", "side": "BLUE", "goals": 1}, {"playerName": "{{uid}}-p2", "side": "ORANGE", "goals": 2}]}
      """
    Then the response status is 200
    And the JSON at "$.payload.blueScore" equals 1
    And the JSON at "$.payload.orangeScore" equals 2
    When I send POST to "/api/v1/matches/drafts" with JSON
      """
      {"externalRef": "discord:p{{uid}}", "source": "DISCORD"}
      """
    Then the JSON at "$.id" equals {{did}}
    When I upload a png file to "/api/v1/matches/drafts/{{did}}/image"
    Then the response status is 200
    And the JSON at "$.imageUrl" exists
    And the JSON at "$.payload.orangeScore" equals 2
    When I send POST to "/api/v1/matches/drafts/{{did}}/confirm" with JSON
      """
      {}
      """
    Then the JSON at "$.status" equals "COMPLETED"
    And I remember the JSON at "$.resultingMatchId" as "mid"
    When I send GET to "/api/v1/matches/{{mid}}"
    Then the JSON at "$.imageUrl" exists
    And the JSON at "$.mazapanSide" equals "BLUE"
    And the JSON at "$.ingestionSource" equals "DISCORD"

  Scenario: A partial update can remove a field and a half-typed draft is only checked at confirm
    Given I send POST to "/api/v1/matches/drafts" with JSON
      """
      {"matchDate": "{{day2}}", "payload": {"blueScore": 5}}
      """
    And I remember the JSON at "$.id" as "did"
    When I send PATCH to "/api/v1/matches/drafts/{{did}}" with JSON
      """
      {"blueScore": null, "orangeScore": 1}
      """
    Then the JSON at "$.payload.blueScore" does not exist
    And the JSON at "$.payload.orangeScore" equals 1
    When I send POST to "/api/v1/matches/drafts/{{did}}/confirm" with JSON
      """
      {}
      """
    Then the response status is 400
