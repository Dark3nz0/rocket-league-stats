@auth
Feature: Roles and tokens
  Runs only against an implementation started with authentication on and one token per role (AUTH_ON=1 and
  TOKEN_VIEWER, TOKEN_CAPTURER, TOKEN_EDITOR, TOKEN_ADMIN in the environment); skipped otherwise.
  VIEWER reads, CAPTURER also adds matches through drafts, EDITOR writes everything, only ADMIN reaches /admin.

  Scenario Outline: Each role can do what it should and nothing more
    Given I set the request header "Authorization" to "Bearer {{token_<role>}}"
    When I send <method> to "<path>" with JSON
      """
      {}
      """
    Then the response status is <status>

    Examples: reading
      | role     | method | path                       | status |
      | viewer   | GET    | /api/v1/records            | 200    |
      | capturer | GET    | /api/v1/records            | 200    |
      | editor   | GET    | /api/v1/records            | 200    |
      | admin    | GET    | /api/v1/records            | 200    |

    Examples: adding matches through drafts
      | role     | method | path                       | status |
      | viewer   | POST   | /api/v1/matches/drafts     | 401    |
      | capturer | POST   | /api/v1/matches/drafts     | 201    |
      | editor   | POST   | /api/v1/matches/drafts     | 201    |

    Examples: changing or deleting what is saved
      | role     | method | path                       | status |
      | viewer   | DELETE | /api/v1/matches/999999999  | 401    |
      | capturer | DELETE | /api/v1/matches/999999999  | 401    |
      | capturer | PUT    | /api/v1/players/999999999  | 401    |
      | editor   | DELETE | /api/v1/matches/999999999  | 404    |
      | editor   | PUT    | /api/v1/players/999999999  | 404    |

    Examples: administration
      | role     | method | path                       | status |
      | viewer   | GET    | /api/v1/admin/audit        | 401    |
      | capturer | GET    | /api/v1/admin/audit        | 401    |
      | editor   | GET    | /api/v1/admin/audit        | 401    |
      | admin    | GET    | /api/v1/admin/audit        | 200    |

  Scenario: A wrong token or wrong credentials get nothing
    Given I set the request header "Authorization" to "Bearer not-a-real-token"
    When I send GET to "/api/v1/records"
    Then the response status is 401
    Given I set the request header "Authorization" to "Basic bm9wZTpub3Bl"
    When I send GET to "/api/v1/records"
    Then the response status is 401

  Scenario: The API documentation stays open
    When I send GET to "/v3/api-docs"
    Then the response status is 200
