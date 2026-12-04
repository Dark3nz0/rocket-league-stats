> **Note:** the code listings that used to be in sections 5-7 now live as real files (`docker-compose.yml`, `backend/`, `migration/`) and were corrected; see `docs/REVIEW.md`. The task plan is `docs/TASKS.md`. Sections 5-7 below are the original, outdated drafts kept for history.

# Engineering Blueprint

# Detailed Architectural Plans & Technical Implementation

## 1\. Detailed Architectural Principles

1. **Strict Backend / Frontend Separation:** The backend is a stateless REST API documented via OpenAPI/Swagger. This allows a web dashboard (Phase 2), a screenshot OCR worker (Phase 3), a future mobile app, and automated replay uploaders like BakkesMod (Phase 4\) to share the exact same backend contracts.  
2. **Single Source of Truth (3NF Normalization):** Static summary tables (`historical_players_2026`, `historical_players_alltime`, `historical_teams_*`) and packed JSON text columns (`players`, `myStats`) are retired. All leaderboards, averages, and win/loss streaks are dynamically calculated from normalized `matches` and `match_player_stats` tables.  
3. **Hexagonal Ingestion Port:** All match data—whether typed manually, parsed from a post-game screenshot, or received from an external API—routes through a single `MatchIngestionPort` interface so validation, team/player resolution, and custom metric calculations (`roscas`, `own_goals`) happen in one place.  
4. **Multi-Architecture Portability:** All Docker images (`postgres:16-alpine`, `eclipse-temurin:21-jre-alpine`) support both `linux/amd64` and `linux/arm64`, enabling seamless migration from an Apple Silicon/Intel Mac to a Raspberry Pi or Cloud host.  
5. **Dormant Security Ready-State:** Role-based access control (`ADMIN`, `EDITOR`, `VIEWER`) is wired into Spring Security and toggled via `APP_AUTH_ENABLED=false` during local development, allowing instant activation when exposed publicly.

## 2\. Phased Delivery Roadmap

### Phase 1: Foundation, Normalization & Data Migration (MVP Backend)

### **Goal:** Stand up PostgreSQL and Spring Boot in Docker, migrate all historical SQLite data with zero loss, and expose documented REST endpoints.

* **Goal:** Retire manual spreadsheet/DB entry on Thursday nights and provide rich post-session review dashboards.  
* **Deliverables:**  
  * Decoupled React \+ TypeScript \+ Tailwind SPA (served via Nginx container).  
  * **Leaderboard Views:** Filterable by `All-Time`, `2026`, or `Custom Date Range` displaying `win_rate`, `avg_roscas`, `avg_mvp`, `avg_goals`, `winning_streak`, `losing_streak`, and `championships`.  
  * **Quick-Entry Form:** Pre-loaded regular player roster, auto-calculated winning side, and automatic `rosca` flagging (`points == 0` with manual override).  
  * **VOD & Notes Review Mode:** Filterable match feed displaying attached screenshots and post-game commentary.

### Phase 3: Screenshot OCR Ingestion Pipeline

* **Goal:** Speed up match capture by letting players drop scoreboard screenshots into a queue for automated stat extraction.  
* **Deliverables:**  
  * Upload endpoint (`POST /api/v1/uploads/pending`) writing to `pending_match_uploads`.  
  * Asynchronous Spring worker (`@Async`) sending scoreboard images to a Vision LLM or local OCR service to populate `extracted_payload` (JSONB).  
  * Side-by-side verification screen in the UI allowing 1-click approval into `MatchIngestionPort`.

### Phase 4: External Replay Sync Port, Auth Activation & Cloud/Pi Deployment

* **Goal:** Support automated capture from PC tools (BakkesMod / Ballchasing.com), enable user roles, and prepare for mobile or cloud hosting.  
* **Deliverables:**  
  * Activate `APP_AUTH_ENABLED=true` with JWT authentication and `ADMIN` / `EDITOR` / `VIEWER` roles.  
  * Implement adapter behind `POST /api/v1/ports/external-replay` to accept normalized replay payloads from BakkesMod plugins or scheduled Ballchasing API polling.  
  * Deploy containers to Raspberry Pi or Cloud PaaS (Railway / Render / VPS) and build optional mobile client against OpenAPI spec.

---

## 4\. Step-by-Step Contributor Setup Guide (Phase 1\)

### Prerequisites

* **Docker Desktop** (Mac/Windows) or **Docker Engine \+ Compose** (Linux/Raspberry Pi)  
* **Java 21 (JDK)** & **Maven 3.9+** (for local IDE development outside Docker)  
* **Python 3.11+** (for running the one-time SQLite migration script)

### Step 1: Initialize Project & Environment

1. Create the directory structure outlined in **Section 2**.  
2. Create `.env` from `.env.example`:  
   ```` ```env ````  
   `POSTGRES_DB=rocket_league`  
   `POSTGRES_USER=rl_admin`  
   `POSTGRES_PASSWORD=changeme_local`  
   `APP_AUTH_ENABLED=false`  
   `APP_UPLOAD_DIR=/app/uploads`  
   ```` ``` ````  
3. *(Optional Mac Backup Tip)* Symlink `./backups` to a folder inside your iCloud Drive or Google Drive so daily automated database dumps are synced off-machine automatically.

### Step 2: Start PostgreSQL & Backup Sidecar

```sh
docker compose up -d db db-backup
```

Verify the database is healthy:

```sh
docker compose ps
```

### Step 3: Build & Start Spring Boot Backend

Place the `pom.xml`, `Dockerfile`, `application.yml`, Flyway SQL script, and Java source files (provided in **Sections 5–7**) into `backend/`, then run:

```sh
docker compose up --build -d backend
```

Flyway will automatically execute `V1__init_normalized_schema.sql` on startup. Confirm the API is live by opening:

* **Swagger UI:** `http://localhost:8080/swagger-ui.html`

### Step 4: Run Legacy SQLite Data Migration

1. Copy your existing SQLite file (`rocket_ia.db`) into the `migration/` folder.  
2. Install Python dependencies and run the ETL script:

```sh
cd migration
pip install psycopg2-binary
python migrate_sqlite_to_pg.py
```

3. Inspect the **Reconciliation Report** printed to the terminal. Ensure `Goals`, `MVP`, and `Roscas` match between your legacy `historical_players_alltime` table and the newly normalized PostgreSQL records.

---

## 5\. Infrastructure & Database Schema Code

### 5.1 `docker-compose.yml`

```` ```yaml ````  
`services:`  
  `db:`  
    `image: postgres:16-alpine`  
    `container_name: rl_postgres`  
    `restart: unless-stopped`  
    `environment:`  
      `POSTGRES_DB: ${POSTGRES_DB:-rocket_league}`  
      `POSTGRES_USER: ${POSTGRES_USER:-rl_admin}`  
      `POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:-changeme_local}`  
    `ports:`  
      `- "5432:5432"`  
    `volumes:`  
      `- pg_data:/var/lib/postgresql/data`  
    `healthcheck:`  
      `test: ["CMD-SHELL", "pg_isready -U ${POSTGRES_USER:-rl_admin} -d ${POSTGRES_DB:-rocket_league}"]`  
      `interval: 5s`  
      `timeout: 5s`  
      `retries: 5`

  `db-backup:`  
    `image: prodrigestivill/postgres-backup-local:16-alpine`  
    `container_name: rl_pg_backup`  
    `restart: unless-stopped`  
    `depends_on:`  
      `db:`  
        `condition: service_healthy`  
    `environment:`  
      `POSTGRES_HOST: db`  
      `POSTGRES_DB: ${POSTGRES_DB:-rocket_league}`  
      `POSTGRES_USER: ${POSTGRES_USER:-rl_admin}`  
      `POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:-changeme_local}`  
      `SCHEDULE: "@daily"`  
      `BACKUP_KEEP_DAYS: 30`  
    `volumes:`  
      `- ./backups:/backups`

  `backend:`  
    `build: ./backend`  
    `container_name: rl_backend`  
    `restart: unless-stopped`  
    `depends_on:`  
      `db:`  
        `condition: service_healthy`  
    `ports:`  
      `- "8080:8080"`  
    `environment:`  
      `SPRING_DATASOURCE_URL: jdbc:postgresql://db:5432/${POSTGRES_DB:-rocket_league}`  
      `SPRING_DATASOURCE_USERNAME: ${POSTGRES_USER:-rl_admin}`  
      `SPRING_DATASOURCE_PASSWORD: ${POSTGRES_PASSWORD:-changeme_local}`  
      `APP_AUTH_ENABLED: ${APP_AUTH_ENABLED:-false}`  
      `APP_UPLOAD_DIR: /app/uploads`  
    `volumes:`  
      `- match_uploads:/app/uploads`

`volumes:`  
  `pg_data:`  
  `match_uploads:`  
```` ``` ````

### 5.2 `backend/src/main/resources/db/migration/V1__init_normalized_schema.sql`

```sql
-- 1. Core Players & Teams
CREATE TABLE players (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(100) UNIQUE NOT NULL,
    platform VARCHAR(30),
    external_platform_id VARCHAR(100),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE teams (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(100) UNIQUE NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE team_members (
    team_id BIGINT NOT NULL REFERENCES teams(id) ON DELETE CASCADE,
    player_id BIGINT NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    PRIMARY KEY (team_id, player_id)
);

-- 2. Normalized Matches
CREATE TABLE matches (
    id BIGSERIAL PRIMARY KEY,
    legacy_sqlite_id INT UNIQUE,
    played_at TIMESTAMPTZ NOT NULL,
    mode VARCHAR(30) NOT NULL,
    blue_team_id BIGINT REFERENCES teams(id),
    orange_team_id BIGINT REFERENCES teams(id),
    blue_score INT NOT NULL,
    orange_score INT NOT NULL,
    winning_side VARCHAR(10) NOT NULL CHECK (winning_side IN ('BLUE', 'ORANGE', 'DRAW')),
    is_championship BOOLEAN NOT NULL DEFAULT FALSE,
    notes TEXT,
    image_url VARCHAR(500),
    ingestion_source VARCHAR(30) NOT NULL DEFAULT 'MANUAL',
    external_match_id VARCHAR(150) UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_matches_played_at ON matches(played_at);

-- 3. Unpacked Player Stats per Match
CREATE TABLE match_player_stats (
    id BIGSERIAL PRIMARY KEY,
    match_id BIGINT NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
    player_id BIGINT NOT NULL REFERENCES players(id) ON DELETE RESTRICT,
    side VARCHAR(10) NOT NULL CHECK (side IN ('BLUE', 'ORANGE')),
    points INT NOT NULL DEFAULT 0,
    goals INT NOT NULL DEFAULT 0,
    assists INT NOT NULL DEFAULT 0,
    saves INT NOT NULL DEFAULT 0,
    shots INT NOT NULL DEFAULT 0,
    own_goals INT NOT NULL DEFAULT 0,
    rosca BOOLEAN NOT NULL DEFAULT FALSE,
    mvp BOOLEAN NOT NULL DEFAULT FALSE,
    UNIQUE (match_id, player_id)
);

CREATE INDEX idx_mps_player_id ON match_player_stats(player_id);

-- 4. Normalized Championships (Replaces j1..j4 columns)
CREATE TABLE championships (
    id BIGSERIAL PRIMARY KEY,
    legacy_sqlite_id INT UNIQUE,
    won_on DATE NOT NULL,
    team_id BIGINT NOT NULL REFERENCES teams(id),
    match_id BIGINT REFERENCES matches(id) ON DELETE SET NULL,
    notes TEXT
);

CREATE TABLE championship_roster (
    championship_id BIGINT NOT NULL REFERENCES championships(id) ON DELETE CASCADE,
    player_id BIGINT NOT NULL REFERENCES players(id) ON DELETE RESTRICT,
    PRIMARY KEY (championship_id, player_id)
);

-- 5. Screenshot OCR Queue (Replaces pending_matches)
CREATE TABLE pending_match_uploads (
    id BIGSERIAL PRIMARY KEY,
    uploaded_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    match_date DATE NOT NULL,
    image_url VARCHAR(500) NOT NULL,
    notes TEXT,
    status VARCHAR(20) NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'OCR_READY', 'COMPLETED', 'DISCARDED')),
    extracted_payload JSONB
);

-- 6. Dormant Auth Tables (Activated when APP_AUTH_ENABLED=true)
CREATE TABLE app_users (
    id BIGSERIAL PRIMARY KEY,
    username VARCHAR(80) UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    player_id BIGINT REFERENCES players(id) ON DELETE SET NULL,
    role VARCHAR(20) NOT NULL DEFAULT 'VIEWER' CHECK (role IN ('ADMIN', 'EDITOR', 'VIEWER')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

---

## 6\. Legacy SQLite to PostgreSQL ETL Script

### `migration/migrate_sqlite_to_pg.py`

```py
import json
import sqlite3
import psycopg2

SQLITE_PATH = "rocket_ia.db"
PG_DSN = "dbname=rocket_league user=rl_admin password=changeme_local host=localhost port=5432"

def get_or_create_player(cur, name: str) -> int:
    clean_name = name.strip()
    cur.execute(
        """
        INSERT INTO players (name) VALUES (%s)
        ON CONFLICT (name) DO UPDATE SET name = EXCLUDED.name
        RETURNING id;
        """,
        (clean_name,)
    )
    return cur.fetchone()[0]

def get_or_create_team(cur, name: str | None) -> int | None:
    if not name or not name.strip():
        return None
    clean_name = name.strip()
    cur.execute(
        """
        INSERT INTO teams (name) VALUES (%s)
        ON CONFLICT (name) DO UPDATE SET name = EXCLUDED.name
        RETURNING id;
        """,
        (clean_name,)
    )
    return cur.fetchone()[0]

def parse_player_entries(players_raw: str | None, my_stats_raw: str | None) -> list[dict]:
    """
    Normalizes JSON blobs from legacy `players` and `myStats` columns into a unified list of player stat dicts.
    Handles both list-of-dicts format and dict-keyed-by-player-name format.
    """
    entries = []
    for raw_blob in (players_raw, my_stats_raw):
        if not raw_blob:
            continue
        parsed = json.loads(raw_blob)
        if isinstance(parsed, list):
            entries.extend(parsed)
        elif isinstance(parsed, dict):
            if "name" in parsed or "player" in parsed:
                entries.append(parsed)
            else:
                for player_name, stats in parsed.items():
                    if isinstance(stats, dict):
                        entries.append({"name": player_name, **stats})
    return entries

def run_migration():
    sq_conn = sqlite3.connect(SQLITE_PATH)
    sq_conn.row_factory = sqlite3.Row
    sq_cur = sq_conn.cursor()

    pg_conn = psycopg2.connect(PG_DSN)
    try:
        with pg_conn:
            with pg_conn.cursor() as pg_cur:
                # 1. Migrate Matches & Unpack JSON Player Stats
                sq_cur.execute("SELECT * FROM matches ORDER BY id ASC")
                for row in sq_cur.fetchall():
                    blue_team_id = get_or_create_team(pg_cur, row["teamBlueName"])
                    orange_team_id = get_or_create_team(pg_cur, row["teamOrangeName"])

                    b_score = row["blueScore"] or 0
                    o_score = row["orangeScore"] or 0
                    outcome = (row["outcome"] or "").upper()
                    if "BLUE" in outcome or b_score > o_score:
                        winning_side = "BLUE"
                    elif "ORANGE" in outcome or o_score > b_score:
                        winning_side = "ORANGE"
                    else:
                        winning_side = "DRAW"

                    pg_cur.execute(
                        """
                        INSERT INTO matches (
                            legacy_sqlite_id, played_at, mode, blue_team_id, orange_team_id,
                            blue_score, orange_score, winning_side, is_championship, notes, image_url
                        ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
                        ON CONFLICT (legacy_sqlite_id) DO NOTHING
                        RETURNING id;
                        """,
                        (
                            row["id"], row["date"], row["mode"] or "UNKNOWN",
                            blue_team_id, orange_team_id, b_score, o_score,
                            winning_side, bool(row["isChampionship"]),
                            row["notes"], row["imageUrl"]
                        )
                    )
                    res = pg_cur.fetchone()
                    if not res:
                        continue
                    new_match_id = res[0]

                    player_entries = parse_player_entries(row["players"], row["myStats"])
                    seen_players = set()
                    for p in player_entries:
                        p_name = p.get("name") or p.get("player")
                        if not p_name or p_name in seen_players:
                            continue
                        seen_players.add(p_name)

                        player_id = get_or_create_player(pg_cur, p_name)
                        side = (p.get("team") or p.get("side") or "BLUE").upper()
                        side = "ORANGE" if "ORANGE" in side else "BLUE"

                        points = int(p.get("points") or p.get("score") or 0)
                        goals = int(p.get("goals") or 0)
                        assists = int(p.get("assists") or 0)
                        saves = int(p.get("saves") or 0)
                        shots = int(p.get("shots") or 0)
                        own_goals = int(p.get("own_goals") or p.get("ownGoals") or 0)
                        mvp = bool(p.get("mvp") or False)
                        rosca = bool(p["rosca"]) if "rosca" in p else (points == 0)

                        pg_cur.execute(
                            """
                            INSERT INTO match_player_stats (
                                match_id, player_id, side, points, goals, assists,
                                saves, shots, own_goals, rosca, mvp
                            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
                            ON CONFLICT (match_id, player_id) DO NOTHING;
                            """,
                            (new_match_id, player_id, side, points, goals, assists, saves, shots, own_goals, rosca, mvp)
                        )

                # 2. Migrate Championships (Unpacking j1..j4)
                sq_cur.execute("SELECT * FROM championships ORDER BY id ASC")
                for row in sq_cur.fetchall():
                    team_id = get_or_create_team(pg_cur, row["team_name"])
                    pg_cur.execute(
                        """
                        INSERT INTO championships (legacy_sqlite_id, won_on, team_id)
                        VALUES (%s, %s, %s)
                        ON CONFLICT (legacy_sqlite_id) DO NOTHING
                        RETURNING id;
                        """,
                        (row["id"], row["date"], team_id)
                    )
                    res = pg_cur.fetchone()
                    if not res:
                        continue
                    champ_id = res[0]
                    for col in ("j1", "j2", "j3", "j4"):
                        if row[col] and row[col].strip():
                            pid = get_or_create_player(pg_cur, row[col])
                            pg_cur.execute(
                                """
                                INSERT INTO championship_roster (championship_id, player_id)
                                VALUES (%s, %s) ON CONFLICT DO NOTHING;
                                """,
                                (champ_id, pid)
                            )

                # 3. Migrate Pending Matches
                sq_cur.execute("SELECT * FROM pending_matches ORDER BY id ASC")
                for row in sq_cur.fetchall():
                    pg_cur.execute(
                        """
                        INSERT INTO pending_match_uploads (match_date, image_url, notes, status)
                        VALUES (%s, %s, %s, 'PENDING');
                        """,
                        (row["date"], row["imageUrl"], row["notes"])
                    )

                # 4. Reconciliation Check against legacy historical_players_alltime
                print("--- RECONCILIATION REPORT ---")
                sq_cur.execute("SELECT name, goals, mvp, roscas FROM historical_players_alltime")
                for legacy in sq_cur.fetchall():
                    pg_cur.execute(
                        """
                        SELECT COALESCE(SUM(mps.goals), 0),
                               COALESCE(SUM(CASE WHEN mps.mvp THEN 1 ELSE 0 END), 0),
                               COALESCE(SUM(CASE WHEN mps.rosca THEN 1 ELSE 0 END), 0)
                        FROM match_player_stats mps
                        JOIN players p ON p.id = mps.player_id
                        WHERE LOWER(p.name) = LOWER(%s);
                        """,
                        (legacy["name"],)
                    )
                    pg_goals, pg_mvp, pg_roscas = pg_cur.fetchone()
                    print(
                        f"{legacy['name']}: "
                        f"Goals (Old={legacy['goals']} vs New={pg_goals}) | "
                        f"MVP (Old={legacy['mvp']} vs New={pg_mvp}) | "
                        f"Roscas (Old={legacy['roscas']} vs New={pg_roscas})"
                    )
    finally:
        sq_conn.close()
        pg_conn.close()

if __name__ == "__main__":
    run_migration()
```

---

## 7\. Spring Boot Backend Starter Code

### 7.1 `backend/pom.xml`

```xml
<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0"
         xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
         xsi:schemaLocation="http://maven.apache.org/POM/4.0.0 https://maven.apache.org/xsd/maven-4.0.0.xsd">
    <modelVersion>4.0.0</modelVersion>
    <parent>
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-parent</artifactId>
        <version>3.3.5</version>
        <relativePath/>
    </parent>

    <groupId>com.thursdayrl</groupId>
    <artifactId>rocket-league-tracker</artifactId>
    <version>0.1.0-SNAPSHOT</version>
    <name>rocket-league-tracker</name>

    <properties>
        <java.version>21</java.version>
    </properties>

    <dependencies>
        <dependency>
            <groupId>org.springframework.boot</groupId>
            <artifactId>spring-boot-starter-web</artifactId>
        </dependency>
        <dependency>
            <groupId>org.springframework.boot</groupId>
            <artifactId>spring-boot-starter-validation</artifactId>
        </dependency>
        <dependency>
            <groupId>org.springframework.boot</groupId>
            <artifactId>spring-boot-starter-data-jpa</artifactId>
        </dependency>
        <dependency>
            <groupId>org.flywaydb</groupId>
            <artifactId>flyway-core</artifactId>
        </dependency>
        <dependency>
            <groupId>org.flywaydb</groupId>
            <artifactId>flyway-database-postgresql</artifactId>
        </dependency>
        <dependency>
            <groupId>org.postgresql</groupId>
            <artifactId>postgresql</artifactId>
            <scope>runtime</scope>
        </dependency>
        <dependency>
            <groupId>org.springframework.boot</groupId>
            <artifactId>spring-boot-starter-security</artifactId>
        </dependency>
        <dependency>
            <groupId>org.springdoc</groupId>
            <artifactId>springdoc-openapi-starter-webmvc-ui</artifactId>
            <version>2.6.0</version>
        </dependency>
        <dependency>
            <groupId>org.projectlombok</groupId>
            <artifactId>lombok</artifactId>
            <optional>true</optional>
        </dependency>
        <dependency>
            <groupId>org.springframework.boot</groupId>
            <artifactId>spring-boot-starter-test</artifactId>
            <scope>test</scope>
        </dependency>
    </dependencies>

    <build>
        <plugins>
            <plugin>
                <groupId>org.springframework.boot</groupId>
                <artifactId>spring-boot-maven-plugin</artifactId>
            </plugin>
        </plugins>
    </build>
</project>
```

### 7.2 `backend/Dockerfile`

```` ```dockerfile ````  
`FROM maven:3.9-eclipse-temurin-21-alpine AS build`  
`WORKDIR /workspace`  
`COPY pom.xml .`  
`RUN mvn dependency:go-offline`  
`COPY src ./src`  
`RUN mvn clean package -DskipTests`

`FROM eclipse-temurin:21-jre-alpine`  
`WORKDIR /app`  
`COPY --from=build /workspace/target/*.jar app.jar`  
`EXPOSE 8080`  
`ENTRYPOINT ["java", "-jar", "app.jar"]`  
```` ``` ````

### 7.3 `backend/src/main/resources/application.yml`

```` ```yaml ````  
`spring:`  
  `application:`  
    `name: rocket-league-tracker`  
  `datasource:`  
    `url: ${SPRING_DATASOURCE_URL:jdbc:postgresql://localhost:5432/rocket_league}`  
    `username: ${SPRING_DATASOURCE_USERNAME:rl_admin}`  
    `password: ${SPRING_DATASOURCE_PASSWORD:changeme_local}`  
  `jpa:`  
    `hibernate:`  
      `ddl-auto: validate`  
    `open-in-view: false`  
  `flyway:`  
    `enabled: true`  
    `locations: classpath:db/migration`

`app:`  
  `auth:`  
    `enabled: ${APP_AUTH_ENABLED:false}`  
  `upload-dir: ${APP_UPLOAD_DIR:./uploads}`

`springdoc:`  
  `swagger-ui:`  
    `path: /swagger-ui.html`  
```` ``` ````

### 7.4 `SecurityConfig.java` (`com.thursdayrl.config`)

```java
package com.thursdayrl.config;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.annotation.method.configuration.EnableMethodSecurity;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.web.SecurityFilterChain;

@Configuration
@EnableWebSecurity
@EnableMethodSecurity
public class SecurityConfig {

    @Value("${app.auth.enabled:false}")
    private boolean authEnabled;

    @Bean
    public SecurityFilterChain filterChain(HttpSecurity http) throws Exception {
        http.csrf(AbstractHttpConfigurer::disable);

        if (!authEnabled) {
            http.authorizeHttpRequests(auth -> auth.anyRequest().permitAll());
        } else {
            http.authorizeHttpRequests(auth -> auth
                .requestMatchers(HttpMethod.GET, "/api/v1/**", "/swagger-ui/**", "/v3/api-docs/**").permitAll()
                .requestMatchers("/api/v1/auth/**").permitAll()
                .anyRequest().authenticated()
            );
            // Attach JWT Filter here in Phase 4
        }
        return http.build();
    }
}
```

### 7.5 JPA Entities (`com.thursdayrl.domain`)

#### `Player.java`

```java
package com.thursdayrl.domain;

import jakarta.persistence.*;
import lombok.*;
import java.time.OffsetDateTime;

@Entity
@Table(name = "players")
@Getter @Setter @NoArgsConstructor @AllArgsConstructor @Builder
public class Player {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, unique = true, length = 100)
    private String name;

    @Column(length = 30)
    private String platform;

    @Column(name = "external_platform_id", length = 100)
    private String externalPlatformId;

    @Column(name = "is_active", nullable = false)
    @Builder.Default
    private boolean active = true;

    @Column(name = "created_at", nullable = false, updatable = false)
    @Builder.Default
    private OffsetDateTime createdAt = OffsetDateTime.now();
}
```

#### `Team.java`

```java
package com.thursdayrl.domain;

import jakarta.persistence.*;
import lombok.*;
import java.time.OffsetDateTime;

@Entity
@Table(name = "teams")
@Getter @Setter @NoArgsConstructor @AllArgsConstructor @Builder
public class Team {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, unique = true, length = 100)
    private String name;

    @Column(name = "created_at", nullable = false, updatable = false)
    @Builder.Default
    private OffsetDateTime createdAt = OffsetDateTime.now();
}
```

#### `Match.java`

```java
package com.thursdayrl.domain;

import jakarta.persistence.*;
import lombok.*;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.List;

@Entity
@Table(name = "matches")
@Getter @Setter @NoArgsConstructor @AllArgsConstructor @Builder
public class Match {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "legacy_sqlite_id", unique = true)
    private Integer legacySqliteId;

    @Column(name = "played_at", nullable = false)
    private OffsetDateTime playedAt;

    @Column(nullable = false, length = 30)
    private String mode;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "blue_team_id")
    private Team blueTeam;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "orange_team_id")
    private Team orangeTeam;

    @Column(name = "blue_score", nullable = false)
    private int blueScore;

    @Column(name = "orange_score", nullable = false)
    private int orangeScore;

    @Enumerated(EnumType.STRING)
    @Column(name = "winning_side", nullable = false, length = 10)
    private Side winningSide;

    @Column(name = "is_championship", nullable = false)
    private boolean championship;

    @Column(columnDefinition = "TEXT")
    private String notes;

    @Column(name = "image_url", length = 500)
    private String imageUrl;

    @Column(name = "ingestion_source", nullable = false, length = 30)
    @Builder.Default
    private String ingestionSource = "MANUAL";

    @Column(name = "external_match_id", unique = true, length = 150)
    private String externalMatchId;

    @OneToMany(mappedBy = "match", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<MatchPlayerStat> playerStats = new ArrayList<>();

    public void addPlayerStat(MatchPlayerStat stat) {
        stat.setMatch(this);
        this.playerStats.add(stat);
    }

    public enum Side {
        BLUE, ORANGE, DRAW
    }
}
```

#### `MatchPlayerStat.java`

```java
package com.thursdayrl.domain;

import jakarta.persistence.*;
import lombok.*;

@Entity
@Table(name = "match_player_stats", uniqueConstraints = {
    @UniqueConstraint(columnNames = {"match_id", "player_id"})
})
@Getter @Setter @NoArgsConstructor @AllArgsConstructor @Builder
public class MatchPlayerStat {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "match_id", nullable = false)
    private Match match;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "player_id", nullable = false)
    private Player player;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 10)
    private Match.Side side;

    @Column(nullable = false)
    private int points;

    @Column(nullable = false)
    private int goals;

    @Column(nullable = false)
    private int assists;

    @Column(nullable = false)
    private int saves;

    @Column(nullable = false)
    private int shots;

    @Column(name = "own_goals", nullable = false)
    private int ownGoals;

    @Column(nullable = false)
    private boolean rosca;

    @Column(nullable = false)
    private boolean mvp;
}
```

### 7.6 Hexagonal Ingestion Service (`com.thursdayrl.ingestion`)

```java
package com.thursdayrl.ingestion;

import com.thursdayrl.domain.*;
import com.thursdayrl.repository.*;
import jakarta.transaction.Transactional;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;

import java.time.OffsetDateTime;
import java.util.List;

@Service
@RequiredArgsConstructor
public class MatchIngestionService implements MatchIngestionPort {

    private final MatchRepository matchRepository;
    private final PlayerRepository playerRepository;
    private final TeamRepository teamRepository;

    @Override
    @Transactional
    public Match ingest(IngestMatchCommand cmd) {
        if (cmd.externalMatchId() != null && matchRepository.existsByExternalMatchId(cmd.externalMatchId())) {
            throw new IllegalStateException("Match already imported for externalMatchId: " + cmd.externalMatchId());
        }

        Team blueTeam = resolveOrCreateTeam(cmd.blueTeamName());
        Team orangeTeam = resolveOrCreateTeam(cmd.orangeTeamName());

        Match.Side winningSide = cmd.blueScore() > cmd.orangeScore() ? Match.Side.BLUE
                : (cmd.orangeScore() > cmd.blueScore() ? Match.Side.ORANGE : Match.Side.DRAW);

        Match match = Match.builder()
                .playedAt(cmd.playedAt() != null ? cmd.playedAt() : OffsetDateTime.now())
                .mode(cmd.mode())
                .blueTeam(blueTeam)
                .orangeTeam(orangeTeam)
                .blueScore(cmd.blueScore())
                .orangeScore(cmd.orangeScore())
                .winningSide(winningSide)
                .championship(cmd.championship())
                .notes(cmd.notes())
                .imageUrl(cmd.imageUrl())
                .ingestionSource(cmd.ingestionSource())
                .externalMatchId(cmd.externalMatchId())
                .build();

        for (IngestMatchCommand.PlayerStatInput p : cmd.players()) {
            Player player = resolveOrCreatePlayer(p.playerName());
            boolean isRosca = p.roscaOverride() != null ? p.roscaOverride() : (p.points() == 0);

            MatchPlayerStat stat = MatchPlayerStat.builder()
                    .player(player)
                    .side(p.side())
                    .points(p.points())
                    .goals(p.goals())
                    .assists(p.assists())
                    .saves(p.saves())
                    .shots(p.shots())
                    .ownGoals(p.ownGoals())
                    .rosca(isRosca)
                    .mvp(p.mvp())
                    .build();
            match.addPlayerStat(stat);
        }

        return matchRepository.save(match);
    }

    private Player resolveOrCreatePlayer(String name) {
        String clean = name.trim();
        return playerRepository.findByNameIgnoreCase(clean)
                .orElseGet(() -> playerRepository.save(Player.builder().name(clean).build()));
    }

    private Team resolveOrCreateTeam(String name) {
        if (name == null || name.isBlank()) return null;
        String clean = name.trim();
        return teamRepository.findByNameIgnoreCase(clean)
                .orElseGet(() -> teamRepository.save(Team.builder().name(clean).build()));
    }

    public record IngestMatchCommand(
            OffsetDateTime playedAt,
            String mode,
            String blueTeamName,
            String orangeTeamName,
            int blueScore,
            int orangeScore,
            boolean championship,
            String notes,
            String imageUrl,
            String ingestionSource,
            String externalMatchId,
            List<PlayerStatInput> players
    ) {
        public record PlayerStatInput(
                String playerName,
                Match.Side side,
                int points,
                int goals,
                int assists,
                int saves,
                int shots,
                int ownGoals,
                Boolean roscaOverride,
                boolean mvp
        ) {}
    }
}
```

### 7.7 Dynamic Leaderboard & Streak Analytics (`com.thursdayrl.stats`)

#### `PlayerLeaderboardDto.java`

```java
package com.thursdayrl.stats;

public record PlayerLeaderboardDto(
        Long playerId,
        String name,
        long matchesPlayed,
        long wins,
        long losses,
        long goals,
        long assists,
        long saves,
        long ownGoals,
        long mvp,
        long roscas,
        double winRate,
        double avgRoscas,
        double avgMvp,
        double avgGoals,
        long championships,
        int winningStreak,
        int losingStreak
) {}
```

#### `StatsQueryRepository.java`

```java
package com.thursdayrl.stats;

import jakarta.persistence.EntityManager;
import jakarta.persistence.PersistenceContext;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public class StatsQueryRepository {

    @PersistenceContext
    private EntityManager em;

    @SuppressWarnings("unchecked")
    public List<PlayerLeaderboardDto> fetchPlayerLeaderboard(Integer year) {
        String sql = """
            WITH filtered_matches AS (
                SELECT
                    mps.player_id,
                    m.id AS match_id,
                    m.played_at,
                    CASE WHEN mps.side = m.winning_side THEN 1 ELSE 0 END AS is_win,
                    CASE WHEN m.winning_side <> 'DRAW' AND mps.side <> m.winning_side THEN 1 ELSE 0 END AS is_loss,
                    mps.goals,
                    mps.assists,
                    mps.saves,
                    mps.own_goals,
                    CASE WHEN mps.mvp THEN 1 ELSE 0 END AS is_mvp,
                    CASE WHEN mps.rosca THEN 1 ELSE 0 END AS is_rosca
                FROM match_player_stats mps
                JOIN matches m ON m.id = mps.match_id
                WHERE (:year IS NULL OR EXTRACT(YEAR FROM m.played_at) = :year)
            ),
            ordered_results AS (
                SELECT
                    player_id,
                    played_at,
                    match_id,
                    is_win,
                    is_loss,
                    SUM(CASE WHEN is_win = prev_win AND is_loss = prev_loss THEN 0 ELSE 1 END)
                        OVER (PARTITION BY player_id ORDER BY played_at DESC, match_id DESC) AS streak_group
                FROM (
                    SELECT
                        player_id,
                        played_at,
                        match_id,
                        is_win,
                        is_loss,
                        LAG(is_win) OVER (PARTITION BY player_id ORDER BY played_at DESC, match_id DESC) AS prev_win,
                        LAG(is_loss) OVER (PARTITION BY player_id ORDER BY played_at DESC, match_id DESC) AS prev_loss
                    FROM filtered_matches
                ) sub
            ),
            current_streaks AS (
                SELECT
                    player_id,
                    CASE WHEN MAX(is_win) = 1 THEN COUNT(*)::int ELSE 0 END AS winning_streak,
                    CASE WHEN MAX(is_loss) = 1 THEN COUNT(*)::int ELSE 0 END AS losing_streak
                FROM ordered_results
                WHERE streak_group = 1
                GROUP BY player_id
            ),
            champ_counts AS (
                SELECT
                    cr.player_id,
                    COUNT(DISTINCT c.id) AS championships
                FROM championship_roster cr
                JOIN championships c ON c.id = cr.championship_id
                WHERE (:year IS NULL OR EXTRACT(YEAR FROM c.won_on) = :year)
                GROUP BY cr.player_id
            )
            SELECT
                p.id AS player_id,
                p.name,
                COUNT(fm.match_id) AS matches_played,
                COALESCE(SUM(fm.is_win), 0) AS wins,
                COALESCE(SUM(fm.is_loss), 0) AS losses,
                COALESCE(SUM(fm.goals), 0) AS goals,
                COALESCE(SUM(fm.assists), 0) AS assists,
                COALESCE(SUM(fm.saves), 0) AS saves,
                COALESCE(SUM(fm.own_goals), 0) AS own_goals,
                COALESCE(SUM(fm.is_mvp), 0) AS mvp,
                COALESCE(SUM(fm.is_rosca), 0) AS roscas,
                ROUND(COALESCE(SUM(fm.is_win)::numeric / NULLIF(COUNT(fm.match_id), 0) * 100, 0), 2) AS win_rate,
                ROUND(COALESCE(SUM(fm.is_rosca)::numeric / NULLIF(COUNT(fm.match_id), 0), 0), 2) AS avg_roscas,
                ROUND(COALESCE(SUM(fm.is_mvp)::numeric / NULLIF(COUNT(fm.match_id), 0), 0), 2) AS avg_mvp,
                ROUND(COALESCE(SUM(fm.goals)::numeric / NULLIF(COUNT(fm.match_id), 0), 0), 2) AS avg_goals,
                COALESCE(cc.championships, 0) AS championships,
                COALESCE(cs.winning_streak, 0) AS winning_streak,
                COALESCE(cs.losing_streak, 0) AS losing_streak
            FROM players p
            LEFT JOIN filtered_matches fm ON fm.player_id = p.id
            LEFT JOIN champ_counts cc ON cc.player_id = p.id
            LEFT JOIN current_streaks cs ON cs.player_id = p.id
            WHERE p.is_active = TRUE
            GROUP BY p.id, p.name, cc.championships, cs.winning_streak, cs.losing_streak
            HAVING COUNT(fm.match_id) > 0 OR COALESCE(cc.championships, 0) > 0
            ORDER BY win_rate DESC, wins DESC, goals DESC
            """;

        List<Object[]> rows = em.createNativeQuery(sql)
                .setParameter("year", year)
                .getResultList();

        return rows.stream().map(r -> new PlayerLeaderboardDto(
                ((Number) r[0]).longValue(),
                (String) r[1],
                ((Number) r[2]).longValue(),
                ((Number) r[3]).longValue(),
                ((Number) r[4]).longValue(),
                ((Number) r[5]).longValue(),
                ((Number) r[6]).longValue(),
                ((Number) r[7]).longValue(),
                ((Number) r[8]).longValue(),
                ((Number) r[9]).longValue(),
                ((Number) r[10]).longValue(),
                ((Number) r[11]).doubleValue(),
                ((Number) r[12]).doubleValue(),
                ((Number) r[13]).doubleValue(),
                ((Number) r[14]).doubleValue(),
                ((Number) r[15]).longValue(),
                ((Number) r[16]).intValue(),
                ((Number) r[17]).intValue()
        )).toList();
    }
}
```

### 7.8 REST Controllers (`com.thursdayrl.api`)

```java
package com.thursdayrl.api;

import com.thursdayrl.domain.Match;
import com.thursdayrl.ingestion.MatchIngestionPort;
import com.thursdayrl.ingestion.MatchIngestionService.IngestMatchCommand;
import com.thursdayrl.stats.PlayerLeaderboardDto;
import com.thursdayrl.stats.StatsQueryRepository;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/v1")
@RequiredArgsConstructor
public class TrackerController {

    private final MatchIngestionPort ingestionPort;
    private final StatsQueryRepository statsRepository;

    @PostMapping("/matches")
    @PreAuthorize("hasAnyRole('ADMIN', 'EDITOR')")
    public ResponseEntity<Long> createMatch(@Valid @RequestBody IngestMatchCommand command) {
        Match saved = ingestionPort.ingest(command);
        return ResponseEntity.status(HttpStatus.CREATED).body(saved.getId());
    }

    @GetMapping("/stats/players")
    public List<PlayerLeaderboardDto> getPlayerLeaderboard(
            @RequestParam(required = false) Integer year) {
        return statsRepository.fetchPlayerLeaderboard(year);
    }
}
```

---

## 8\. Collaboration & Task Division Guidelines

For multiple developers working on this repository simultaneously:

* **Branching Strategy:** Use `main` as the stable deployable branch and feature branches prefixed by phase (`feat/p1-repositories`, `feat/p1-team-stats`, `feat/p2-dashboard-ui`, `feat/p3-ocr-worker`).  
* **Contract-First Handoffs:** Backend contributors should update DTOs and verify `/v3/api-docs` before frontend contributors generate TypeScript types (`openapi-typescript`), preventing integration drift.  
* **Database Changes:** Never edit `V1__init_normalized_schema.sql` once shared; always add incremental Flyway migrations (`V2__...`, `V3__...`).
