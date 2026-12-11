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

  # Two screenshots per game: a roster screenshot when the game starts, the final scoreboard at the end, typed commands in between.
  # These scenarios run without a reader, so what is checked is the evidence bookkeeping and the typed layer.
  Scenario: A draft keeps both screenshots as evidence, each with its kind
    Given I send POST to "/api/v1/matches/drafts" with JSON
      """
      {"matchDate": "{{day2}}"}
      """
    And I remember the JSON at "$.id" as "did"
    When I upload a png file to "/api/v1/matches/drafts/{{did}}/image?kind=ROSTER"
    Then the response status is 200
    And the JSON at "$.evidence" has 1 items
    And the JSON at "$.evidence[0].kind" equals "ROSTER"
    When I upload a webp file to "/api/v1/matches/drafts/{{did}}/image"
    Then the response status is 200
    And the JSON at "$.evidence" has 2 items
    And the JSON at "$.evidence[1].kind" equals "SCOREBOARD"

  Scenario: The same image sent twice to one draft is stored once
    Given I send POST to "/api/v1/matches/drafts" with JSON
      """
      {"matchDate": "{{day2}}"}
      """
    And I remember the JSON at "$.id" as "did"
    When I upload a png file to "/api/v1/matches/drafts/{{did}}/image?kind=SCOREBOARD"
    And I upload a png file to "/api/v1/matches/drafts/{{did}}/image?kind=SCOREBOARD"
    Then the response status is 200
    And the JSON at "$.evidence" has 1 items

  Scenario: An unknown evidence kind is rejected
    Given I send POST to "/api/v1/matches/drafts" with JSON
      """
      {"matchDate": "{{day2}}"}
      """
    And I remember the JSON at "$.id" as "did"
    When I upload a png file to "/api/v1/matches/drafts/{{did}}/image?kind=SELFIE"
    Then the response status is 400

  Scenario: Typed values survive a screenshot arriving later (typed roster, then the final table)
    Given I send POST to "/api/v1/matches/drafts" with JSON
      """
      {"matchDate": "{{day2}}", "payload": {"mode": "2V2", "players": [{"playerName": "{{uid}}-b1", "side": "BLUE"}, {"playerName": "{{uid}}-b2", "side": "ORANGE"}]}}
      """
    And I remember the JSON at "$.id" as "did"
    When I upload a png file to "/api/v1/matches/drafts/{{did}}/image"
    Then the response status is 200
    And the JSON at "$.payload.mode" equals "2V2"
    And the JSON at "$.payload.players" has 2 items
    And the JSON at "$.imageUrl" exists
    And the JSON at "$.conflicts" has 0 items

  Scenario: A screenshot sent as the roster starts the draft with its kind
    When I upload a png file to "/api/v1/matches/screenshot?kind=ROSTER"
    Then the response status is 200
    And I remember the JSON at "$.draftId" as "did"
    When I send GET to "/api/v1/matches/drafts/{{did}}"
    Then the JSON at "$.evidence[0].kind" equals "ROSTER"

  # The open draft of the day: clients (chat bot, apps) never remember draft ids.
  Scenario: There is no open draft until something starts one
    When I send GET to "/api/v1/matches/drafts/open?date={{day}}"
    Then the response status is 404

  Scenario: Starting the open draft twice returns the same draft
    When I send POST to "/api/v1/matches/drafts/open" with JSON
      """
      {"matchDate": "{{day}}", "source": "DISCORD"}
      """
    Then the response status is 200
    And I remember the JSON at "$.id" as "did"
    When I send POST to "/api/v1/matches/drafts/open" with JSON
      """
      {"matchDate": "{{day}}", "source": "DISCORD"}
      """
    Then the JSON at "$.id" equals {{did}}
    When I send GET to "/api/v1/matches/drafts/open?date={{day}}"
    Then the JSON at "$.id" equals {{did}}
    And the JSON at "$.source" equals "DISCORD"

  Scenario: A screenshot without a draft id lands in the open draft of the day, and the next one in the same draft
    When I upload a png file to "/api/v1/matches/drafts/open/image?date={{day}}&source=DISCORD"
    Then the response status is 200
    And I remember the JSON at "$.id" as "did"
    And the JSON at "$.evidence" has 1 items
    When I upload a webp file to "/api/v1/matches/drafts/open/image?date={{day}}&source=DISCORD"
    Then the JSON at "$.id" equals {{did}}
    And the JSON at "$.evidence" has 2 items

  Scenario: A finished draft is no longer the open one
    When I send POST to "/api/v1/matches/drafts/open" with JSON
      """
      {"matchDate": "{{day}}"}
      """
    And I remember the JSON at "$.id" as "did"
    And I send POST to "/api/v1/matches/drafts/{{did}}/discard"
    When I send GET to "/api/v1/matches/drafts/open?date={{day}}"
    Then the response status is 404

  Scenario: A players list sent with default numbers is accepted by the open draft
    When I send POST to "/api/v1/matches/drafts/open" with JSON
      """
      {"matchDate": "{{day}}"}
      """
    And I remember the JSON at "$.id" as "did"
    And I send PATCH to "/api/v1/matches/drafts/{{did}}" with JSON
      """
      {"players": [{"playerName": "{{uid}}-p1", "side": "BLUE", "points": 0, "goals": 0, "mvp": false, "bot": false},
                   {"playerName": "{{uid}}-p2", "side": "ORANGE", "points": 250, "goals": 2}]}
      """
    Then the JSON at "$.payload.players" has 2 items
    And the JSON at "$.payload.players[1].goals" equals 2

  Scenario: A wrong screenshot can be removed from the open draft
    When I upload a png file to "/api/v1/matches/drafts/open/image?date={{day}}&source=DISCORD"
    Then the JSON at "$.evidence" has 1 items
    And I remember the JSON at "$.id" as "did"
    And I remember the JSON at "$.evidence[0].id" as "eid"
    And I remember the JSON at "$.imageAssetId" as "aid"
    When I upload a webp file to "/api/v1/matches/drafts/open/image?date={{day}}&source=DISCORD"
    Then the JSON at "$.evidence" has 2 items
    When I send DELETE to "/api/v1/matches/drafts/{{did}}/evidence/{{eid}}"
    Then the response status is 200
    And the JSON at "$.evidence" has 1 items
    When I send DELETE to "/api/v1/matches/drafts/{{did}}/evidence/{{eid}}"
    Then the response status is 404

  Scenario: A draft says which layers feed it
    When I send POST to "/api/v1/matches/drafts/open" with JSON
      """
      {"matchDate": "{{day}}"}
      """
    And I remember the JSON at "$.id" as "did"
    Then the JSON at "$.sources" has 0 items
    When I send PATCH to "/api/v1/matches/drafts/{{did}}" with JSON
      """
      {"blueScore": 1}
      """
    Then the JSON at "$.sources" contains "typed"

  Scenario: Several bots with the same name stay separate players
    When I send POST to "/api/v1/matches/drafts/open" with JSON
      """
      {"matchDate": "{{day}}"}
      """
    And I remember the JSON at "$.id" as "did"
    And I send PATCH to "/api/v1/matches/drafts/{{did}}" with JSON
      """
      {"players": [{"playerName": "{{uid}}-h1", "side": "BLUE"}, {"playerName": "Bot", "side": "BLUE", "bot": true}, {"playerName": "Bot", "side": "BLUE", "bot": true},
                   {"playerName": "{{uid}}-h2", "side": "ORANGE"}, {"playerName": "Bot", "side": "ORANGE", "bot": true}]}
      """
    Then the JSON at "$.payload.players" has 5 items
    When I send PATCH to "/api/v1/matches/drafts/{{did}}" with JSON
      """
      {"mode": "3V3"}
      """
    Then the JSON at "$.payload.players" has 5 items

  Scenario: The same image sent again with another kind is relabelled
    When I upload a png file to "/api/v1/matches/drafts/open/image?date={{day}}&kind=SCOREBOARD"
    Then the JSON at "$.evidence[0].kind" equals "SCOREBOARD"
    And I remember the JSON at "$.id" as "did"
    When I upload a png file to "/api/v1/matches/drafts/{{did}}/image?kind=ROSTER"
    Then the JSON at "$.evidence" has 1 items
    And the JSON at "$.evidence[0].kind" equals "ROSTER"

  Scenario: A dry run shows the result but saves nothing and leaves the draft open
    Given I upload a png file to "/api/v1/matches/screenshot?externalRef=discord:dr{{uid}}&source=DISCORD&playedOn={{day2}}"
    And I remember the JSON at "$.draftId" as "did"
    When I send PUT to "/api/v1/matches/drafts/{{did}}" with JSON
      """
      {"playedOn": "{{day2}}", "blueScore": 3, "orangeScore": 1,
       "players": [{"playerName": "{{uid}}-dr1", "side": "BLUE", "goals": 3}, {"playerName": "{{uid}}-dr2", "side": "ORANGE", "goals": 1}]}
      """
    Then the response status is 200
    When I send POST to "/api/v1/matches/drafts/{{did}}/dry-run" with JSON
      """
      {}
      """
    Then the response status is 200
    And the JSON at "$.persisted" equals false
    And the JSON at "$.blueScore" equals 3
    When I send GET to "/api/v1/matches/drafts/{{did}}"
    Then the JSON at "$.status" equals "OCR_READY"
    When I send GET to "/api/v1/matches?from={{day2}}&to={{day2}}"
    Then the response status is 200
    And the JSON at "$.totalElements" equals 0
    When I send POST to "/api/v1/matches/drafts/{{did}}/confirm" with JSON
      """
      {}
      """
    Then the JSON at "$.status" equals "COMPLETED"
