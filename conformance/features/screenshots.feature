@BR-SCREENSHOTS
Feature: Match screenshots
  A screenshot is stored through the configured asset provider (local folder, S3...), never in the database.
  What happens besides storing it is a setting: STORE_ONLY, or READ_AND_STORE (read the scoreboard into a draft to confirm).
  These scenarios run with the default settings: STORE_ONLY.

  Scenario: Uploading a screenshot stores it and reads nothing
    When I upload a png file to "/api/v1/matches/screenshot"
    Then the response status is 200
    And the JSON at "$.mode" equals "STORE_ONLY"
    And the JSON at "$.readerStatus" equals "STORED_ONLY"
    And the JSON at "$.draft" is null
    And the JSON at "$.asset.id" exists
    And the JSON at "$.asset.provider" equals "LOCAL"
    And I remember the JSON at "$.asset.id" as "assetId"
    When I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 1, "orangeScore": 0, "imageAssetId": {{assetId}},
       "players": [{"playerName": "{{uid}}-s1", "side": "BLUE"}, {"playerName": "{{uid}}-s2", "side": "ORANGE"}]}
      """
    Then the response status is 201
    And the JSON at "$.imageUrl" exists

  Scenario: A screenshot can be attached to a match afterwards
    Given I send POST to "/api/v1/matches" with JSON
      """
      {"playedOn": "{{day}}", "blueScore": 1, "orangeScore": 0,
       "players": [{"playerName": "{{uid}}-a1", "side": "BLUE"}, {"playerName": "{{uid}}-a2", "side": "ORANGE"}]}
      """
    And I remember the JSON at "$.id" as "mid"
    And the JSON at "$.imageUrl" is null
    When I upload a jpeg file to "/api/v1/matches/{{mid}}/image"
    Then the response status is 201
    When I send GET to "/api/v1/matches/{{mid}}"
    Then the JSON at "$.imageUrl" exists

  Scenario: Bad screenshots and unknown matches are rejected
    When I upload a text file to "/api/v1/matches/screenshot"
    Then the response status is 415
    When I upload a huge file to "/api/v1/matches/screenshot"
    Then the response status is 413
    And the response is a problem document
    When I upload a png file to "/api/v1/matches/999999999/image"
    Then the response status is 404

  Scenario: Unattached uploads are reported but kept until you confirm
    Given I upload a png file to "/api/v1/matches/screenshot"
    When I send GET to "/api/v1/admin/assets/orphans?olderThanHours=24"
    Then the response status is 200
    And the JSON at "$.deleted" equals 0
    When I send DELETE to "/api/v1/admin/assets/orphans?olderThanHours=24"
    Then the JSON at "$.deleted" equals 0
