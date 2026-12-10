# ADR 0004: One responsive web app with role-scoped areas, calling the REST API directly (no BFF now)

Status: accepted (decided by the product owner, 2026-12-09)

## Context
The plan had a frontend (dashboards, quick-entry form, admin) and a separate "mobile page" for capture on a phone. They
would share the same generated API client and the same roles, so two products would duplicate work. A native mobile app
is a different thing and is far in the future. The question was also raised whether a Backend For Frontend (BFF) is needed.

## Decision
- **One web app**, installable on a phone as a PWA, with a phone-sized layout of the same screens. There is no separate
  "mobile page".
- **Role-scoped areas**: **Dashboards** (VIEWER and up), **Capture** (CAPTURER and up: quick entry, here-now list, photo,
  confirm drafts; replaces the separate quick-entry form F-4 and the mobile page C-7) and **Admin** (ADMIN). What the app
  shows depends on the caller's role; the REST API still enforces every role check.
- **The web app calls the REST API directly** with the client generated from `spec/openapi.json`. **No BFF for now**: one
  client, about 8 trusted users on a LAN, and a fixed contract (ADR 0001).
- **A native mobile app** stays on the roadmap as a far-future item (L-5), built on the same contract.

## Consequences
- One generated client, one set of roles, one build.
- A BFF can be added later without changing the contract or the schema. Revisit when JWT login is built (L-2: a BFF could keep
  the real token server-side and give the browser a session cookie) or when a native app needs differently shaped payloads.
- `source = MOBILE_APP` stays in the database as a capture source name (V13 is applied; names of applied data are not
  renamed). It means "captured from the web app on a phone".
