# Entity-relationship diagram (full schema)

Generated from `db/migrations/*.sql` (every table, column, primary key and foreign key). Do not edit by hand: after a schema change run

```sh
python spec/tools/er_diagram.py   # copy the output into the mermaid block below
```

The lighter diagram in [SYSTEM-OVERVIEW.md](SYSTEM-OVERVIEW.md) shows only the main relationships. `audit_log` has no foreign keys on purpose: it records the primary key of any table as text.

```mermaid
erDiagram
    players ||--o{ player_aliases : "player_id"
    storage_providers ||--o{ assets : "provider_code"
    teams ||--o{ team_names : "team_id"
    teams ||--o{ team_logos : "team_id"
    logo_kinds ||--o{ team_logos : "kind_code"
    assets ||--o{ team_logos : "asset_id"
    game_modes ||--o{ matches : "game_mode_id"
    teams ||--o{ matches : "blue_team_id"
    teams ||--o{ matches : "orange_team_id"
    assets ||--o{ matches : "image_asset_id"
    ingestion_sources ||--o{ matches : "ingestion_source"
    matches ||--o{ match_player_stats : "match_id"
    players ||--o{ match_player_stats : "player_id"
    teams ||--o{ championships : "team_id"
    matches ||--o{ championships : "match_id"
    championships ||--o{ championship_roster : "championship_id"
    players ||--o{ championship_roster : "player_id"
    assets ||--o{ pending_match_uploads : "image_asset_id"
    matches ||--o{ pending_match_uploads : "resulting_match_id"
    players ||--o{ app_users : "player_id"
    app_users ||--o{ user_roles : "user_id"
    roles ||--o{ user_roles : "role_code"
    players ||--o{ player_skill_ratings : "player_id"
    skills ||--o{ player_skill_ratings : "skill_code"
    players ||--o{ player_logos : "player_id"
    logo_kinds ||--o{ player_logos : "kind_code"
    assets ||--o{ player_logos : "asset_id"
    record_definitions ||--o{ record_entries : "record_code"
    players ||--o{ record_entries : "player_id"
    teams ||--o{ record_entries : "team_id"
    teams ||--o{ team_members : "team_id"
    players ||--o{ team_members : "player_id"
    assets ||--o{ tournaments : "logo_asset_id"
    tournaments ||--o{ tournament_format_links : "tournament_id"
    tournament_formats ||--o{ tournament_format_links : "format_code"
    record_definitions ||--o{ record_aliases : "record_code"
    tournaments ||--o{ tournament_placements : "tournament_id"
    players ||--o{ tournament_placements : "player_id"
    player_aliases {
        bigint id PK
        bigint player_id FK
        varchar alias
        timestamptz created_at
    }
    tournament_bracket_types {
        varchar code PK
        varchar name
    }
    game_modes {
        smallserial id PK
        varchar code
    }
    ingestion_sources {
        varchar code PK
    }
    roles {
        varchar code PK
    }
    storage_providers {
        varchar code PK
    }
    assets {
        bigserial id PK
        varchar provider_code FK
        varchar storage_key
        varchar content_type
        bigint size_bytes
        varchar sha256
        timestamptz created_at
    }
    known_bot_names {
        bigserial id PK
        varchar name
        timestamptz created_at
    }
    logo_kinds {
        varchar code PK
    }
    players {
        bigserial id PK
        varchar name
        varchar platform
        varchar external_platform_id
        boolean is_active
        boolean is_bot
        timestamptz created_at
    }
    teams {
        bigserial id PK
        timestamptz created_at
    }
    team_names {
        bigserial id PK
        bigint team_id FK
        varchar name
        date valid_from
        date valid_to
        timestamptz created_at
    }
    team_logos {
        bigserial id PK
        bigint team_id FK
        varchar kind_code FK
        bigint asset_id FK
        text description
        date valid_from
        date valid_to
        timestamptz created_at
    }
    matches {
        bigserial id PK
        bigint legacy_sqlite_id
        date played_on
        timestamptz played_at
        smallint game_mode_id FK
        bigint blue_team_id FK
        bigint orange_team_id FK
        int blue_score
        int orange_score
        boolean blue_led
        boolean orange_led
        boolean went_overtime
        boolean is_final
        text notes
        bigint image_asset_id FK
        varchar ingestion_source FK
        varchar external_match_id
        timestamptz created_at
    }
    match_player_stats {
        bigint match_id PK,FK
        bigint player_id PK,FK
        varchar side
        int points
        int goals
        int assists
        int saves
        int shots
        int own_goals
        boolean mvp
    }
    championships {
        bigserial id PK
        bigint legacy_sqlite_id
        date won_on
        bigint team_id FK
        bigint match_id FK
        text notes
        timestamptz created_at
    }
    championship_roster {
        bigint championship_id PK,FK
        bigint player_id PK,FK
    }
    pending_match_uploads {
        bigserial id PK
        bigint legacy_sqlite_id
        timestamptz uploaded_at
        date match_date
        bigint image_asset_id FK
        text notes
        varchar status
        jsonb extracted_payload
        bigint resulting_match_id FK
    }
    app_users {
        bigserial id PK
        varchar username
        varchar password_hash
        bigint player_id FK
        timestamptz created_at
    }
    user_roles {
        bigint user_id PK,FK
        varchar role_code PK,FK
    }
    audit_log {
        bigserial id PK
        varchar table_name
        varchar row_pk
        varchar action
        timestamptz changed_at
        varchar changed_by
        jsonb old_data
        jsonb new_data
    }
    skills {
        varchar code PK
        varchar name
        text description
        smallint sort_order
    }
    player_skill_ratings {
        bigserial id PK
        bigint player_id FK
        varchar skill_code FK
        smallint rating
        date rated_on
        text notes
        timestamptz created_at
    }
    player_logos {
        bigserial id PK
        bigint player_id FK
        varchar kind_code FK
        bigint asset_id FK
        text description
        date valid_from
        date valid_to
        timestamptz created_at
    }
    record_definitions {
        varchar code PK
        varchar name
        text description
        varchar unit
        varchar source
        smallint sort_order
    }
    record_entries {
        bigserial id PK
        varchar record_code FK
        numeric value_numeric
        varchar value_text
        varchar holder_text
        bigint player_id FK
        bigint team_id FK
        date achieved_on
        text notes
        timestamptz created_at
    }
    team_members {
        bigint team_id PK,FK
        bigint player_id PK,FK
        varchar source
    }
    tournament_formats {
        varchar code PK
        varchar name
    }
    tournaments {
        bigserial id PK
        varchar name
        varchar challonge_url
        varchar organizer
        text rules
        bigint logo_asset_id FK
        date held_on
        timestamptz created_at
    }
    tournament_format_links {
        bigint tournament_id PK,FK
        varchar format_code PK,FK
    }
    record_aliases {
        varchar record_code PK,FK
        varchar alias PK
    }
    tournament_placements {
        bigserial id PK
        bigint tournament_id FK
        smallint place
        bigint player_id FK
        varchar team_name
    }
```
