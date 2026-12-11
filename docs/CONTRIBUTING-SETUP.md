# Contributor Setup Guide (Unix / Linux / macOS)

Goal: from a clean machine to a running stack (Postgres + API) and a passing build.
Commands are given for Debian/Ubuntu (`apt`) and macOS (`brew`). Other distros: use the equivalent package names.

Before starting, pick a task from [TASKS.md](TASKS.md), one PR per task.

---

## 1. Must-have tools

| Tool | Version | Used for |
|---|---|---|
| Git | any recent | source control |
| JDK | **21** | build/run the backend |
| Maven | 3.9+ | build (`mvn`) |
| **Docker** (Engine/CLI + Compose v2) | recent | **required**: Postgres, backup sidecar, full stack, integration tests. Which runtime provides it is your choice (see below) |
| PostgreSQL client (`psql`) | 16 | inspect/restore the DB (server runs in Docker) |
| Python | 3.11+ | legacy SQLite migration scripts (`migration/`) |
| curl | any | quick API calls |

### Git
```sh
sudo apt update && sudo apt install -y git      # Debian/Ubuntu
brew install git                                 # macOS
git --version
```

### Java 21 + Maven
SDKMAN is the easiest way and avoids system conflicts:
```sh
curl -s "https://get.sdkman.io" | bash
source ~/.sdkman/bin/sdkman-init.sh
sdk install java 21-tem          # Temurin 21 (pick the latest 21.x)
sdk install maven
java -version                    # must print 21
mvn -version
```
Alternatives: `sudo apt install -y openjdk-21-jdk maven` or `brew install openjdk@21 maven`
(on macOS, follow the brew caveat to link the JDK onto your `PATH`).

### Docker + Compose (required)
Docker is a must for this project: the database runs in a container and so does the full stack. What is *not*
fixed is **which program gives you Docker**. Anything that provides a working `docker` CLI and `docker compose`
(v2) is fine:

| Platform | Options (pick one) |
|---|---|
| Linux | Docker Engine + Compose plugin (https://docs.docker.com/engine/install/); Podman with its Docker compatibility is also possible but untested here |
| macOS | **Colima** (free, command line; what some of the team uses), Docker Desktop, Rancher Desktop, OrbStack |
| Windows | use WSL2 and follow the Linux steps, or Docker Desktop |

Linux: allow your user without sudo.
```sh
sudo usermod -aG docker "$USER"   # log out and back in afterwards
```

macOS with Colima (the Docker CLI and Compose are separate packages from Colima):
```sh
brew install colima docker docker-compose
mkdir -p ~/.docker/cli-plugins
ln -sfn "$(brew --prefix)/opt/docker-compose/bin/docker-compose" ~/.docker/cli-plugins/docker-compose
colima start --cpu 2 --memory 4          # start it again after every reboot; `colima status`, `colima stop`
```
macOS with Docker Desktop: `brew install --cask docker`, then open the app once.

Whatever you use, this must work before you continue:
```sh
docker --version
docker compose version
docker run --rm hello-world
```

### PostgreSQL client (server comes from Docker)
```sh
sudo apt install -y postgresql-client            # Debian/Ubuntu
brew install libpq && brew link --force libpq    # macOS
psql --version
```
You do not need a local Postgres server; `docker compose` provides PostgreSQL 16.
If you prefer one outside Docker, install PostgreSQL 16 and create the DB/user from `.env.example`.

### Python 3.11+
```sh
sudo apt install -y python3 python3-venv python3-pip   # Debian/Ubuntu
brew install python                                      # macOS
python3 --version
```

### curl
```sh
sudo apt install -y curl        # usually preinstalled
brew install curl
```

### Clone and verify the whole setup
```sh
git clone git@github.com:Dark3nz0/rocket-league-stats.git
cd rocket-league-stats
cp .env.example .env                              # edit passwords if you like
docker compose up -d db                           # wait until healthy
docker compose ps

cd backend
mvn verify                                        # build + tests
SPRING_DATASOURCE_URL=jdbc:postgresql://localhost:5432/rocket_league \
  mvn spring-boot:run                             # Flyway applies db/migrations on startup
```
Check it works:
```sh
curl -s localhost:8080/api/v1/stats/players          # [] on an empty DB
open http://localhost:8080/swagger-ui.html           # xdg-open on Linux
```
Credential for the Discord bot and the web app: generate a secret (`openssl rand -hex 32`), put `APP_SERVICE_TOKEN=<secret>` and `APP_AUTH_ENABLED=true` in `.env` (git-ignored) and restart the backend. The clients send `Authorization: Bearer <secret>` and get the EDITOR role (read and write, not `/api/v1/admin`). Optional second and third secrets: `APP_READONLY_TOKEN` (VIEWER, read only) and `APP_CAPTURE_TOKEN` (CAPTURER, may only add matches through drafts). Your own scripts and the conformance suite use a fourth secret, `APP_ADMIN_TOKEN` (ADMIN): `scripts/api.sh GET /api/v1/records` reads it from `.env`, and `API_TOKEN=<admin token> behave conformance/features` runs the 210 normal scenarios with auth on; the 18 role scenarios also need `TOKEN_VIEWER`, `TOKEN_CAPTURER`, `TOKEN_EDITOR` and `TOKEN_ADMIN` (`AUTH_ON=1 conformance/run_isolated.sh` sets everything up on the throwaway stack and runs all 221). The ETL scripts in `migration/` write straight to PostgreSQL and need no token. The Discord bot uses the EDITOR token for users on its allow-list and the read-only token for everybody else. With auth off (the default) the token is ignored and the API stays open on the LAN. The bot should also send `X-Actor: discord:<user>` so the audit log names who entered each match.

Dashboards in Docker: `docker compose --profile web up -d --build web`, then open http://localhost:8081 (port `WEB_PORT`) and paste a read-only token once. nginx serves the build and proxies `/api` to the backend, so there is no CORS to set up. For editing the frontend use `npm run dev` in `frontend/` instead.

Run the bot: with `APP_SERVICE_TOKEN`, `APP_READONLY_TOKEN` and the three `DISCORD_*` values in `.env` and `APP_AUTH_ENABLED=true`, `docker compose --profile bot up -d --build bot`. It gets only the editor and read-only tokens. Logs: `docker compose logs -f bot` (look for "connected as ... listening in channel"). Unit tests: `cd bot && python3 -m unittest discover -s tests -t .` (needs `requests`). The open match and the night's roster survive restarts (volume `bot_data`); the match itself lives in the API as a draft. Helper-script checks (no Docker): `bash scripts/tests/run.sh`.

Discord side (for the bot, C-6): in the Discord Developer Portal create an application and a bot, copy the bot token into `.env` as `DISCORD_TOKEN` (never into the repo), enable the Message Content intent, invite the bot to the server with the permissions View Channel, Send Messages, Read Message History and Attach Files, and create one private text channel (for example `#💻-rl-capture`) that only the players and the bot can see. The bot listens only in that channel.

### Reading screenshots (optional)

The bot and the API store every screenshot. Turning on a **reader** also fills in the match from the picture (you always confirm with `!ok`). Settings go in `.env` (git-ignored; `.env.example` shows the names), then restart.

| Reader | What it needs | Settings |
|---|---|---|
| `PYTHON_OCR` (local, no key, no cost per photo) | `python ocr-py/tools/export_paddle_onnx.py` once (needs paddleocr and paddle2onnx in a venv; writes about 140 MB to the git-ignored `ocr-py/models/onnx/`), then `docker compose --profile ocr up -d --build ocr` | `APP_SCREENSHOT_MODE=READ_AND_STORE`, `APP_SCREENSHOT_READER=PYTHON_OCR,NONE` |
| `CLAUDE_VISION` (API, a few cents per photo) | `ANTHROPIC_API_KEY=...` | `APP_SCREENSHOT_MODE=READ_AND_STORE`, `APP_SCREENSHOT_READER=CLAUDE_VISION,NONE` |
| both, local first | the two above | `APP_SCREENSHOT_READER=PYTHON_OCR,CLAUDE_VISION,NONE` and `APP_SCREENSHOT_PYTHON_OCR_REJECT_REVIEW=true`: a reading the local reader flags for review is read again by Claude |

Then `docker compose up -d --build backend` (or `scripts/session.sh restart`). Check with `scripts/session.sh doctor`. Without a reader the pictures are stored and the data is typed. Accuracy of the local reader on 93 held-out photos: 98.5% of cells, 84 photos fully right (see `ocr-py/README.md`). Test screenshots for trying a reader live in `legacy/data/screenshots/` (git-ignored, never committed).

### Setting up a match night (what people do)

Rehearsing without keeping anything: type `!probar` instead of `!ok` (shows the result, saves nothing), or set `BOT_DRY_RUN=true` in `.env` and restart the bot so `!ok` never saves. Follow [CAPTURE-GUIDE.md](CAPTURE-GUIDE.md) (players) and [discord-bot/COMMANDS.md](discord-bot/COMMANDS.md) (every command). In short: type the teams or send the start screenshot, play, send the final screenshot, check with `!ver`, save with `!ok`.

Full stack in containers instead: `docker compose up -d --build` (verified on macOS with Colima: db, backup and backend all come up; the API answers on :8080).

Smoke test of the containerized stack:
```sh
docker compose ps                                      # db healthy, backend running
curl -s localhost:8080/api/v1/stats/players
conformance/run_isolated.sh                                   # 210 scenarios pass (18 auth-only ones are skipped; AUTH_ON=1 runs all 228); own throwaway database, nothing written to yours
BASE_URL=http://localhost:8080 behave conformance/features   # 210 scenarios pass with auth off   # alternative: writes test rows into the database behind :8080
```
Conformance scenarios leave test data behind: before importing real data run `docker compose down -v && docker compose up -d --build`.

### Run the conformance suite (BDD)
Black-box tests of the REST behaviour; they only need a running API. See [../conformance/README.md](../conformance/README.md).
```sh
python3 -m venv .venv && source .venv/bin/activate && pip install -r conformance/requirements.txt
BASE_URL=http://localhost:8080 behave conformance/features
python spec/tools/openapi.py check http://localhost:8080      # contract drift
```
Changed the API? `python spec/tools/openapi.py export` and commit `spec/openapi.json`.

### Database access from the terminal
```sh
psql "postgresql://rl_admin:changeme_local@localhost:5432/rocket_league"   # use POSTGRES_HOST_PORT if you set it
\dt        -- tables
\dv        -- views (v_player_totals, v_match_results, ...)
```

### Legacy data migration (only if you own the legacy files)
Inputs go in `legacy/data/` (git-ignored, never commit them): `rocket_ia.db`, `mssql/*.csv` (exported from the SQL Server backup, see [legacy/README.md](../legacy/README.md)) and the optional hint files named in the root README.
```sh
cd migration
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
python profile_sqlite.py                 # reads ../legacy/data/rocket_ia.db
python migrate_sqlite_to_pg.py --dry-run --me <your player name>
sh load_all.sh <your player name> <team logos folder id> [<player logos folder id>]   # whole load, empty database
```
The scripts read `POSTGRES_HOST`, `POSTGRES_PORT`, `POSTGRES_DB`, `POSTGRES_USER` and `POSTGRES_PASSWORD` (export the `.env` values; `POSTGRES_PORT` is the host port, 5433 if you changed it). Drive folders are public listings; nothing is downloaded, files are stored as links.

### Common problems
| Symptom | Fix |
|---|---|
| `port 5432 already in use` or `role "rl_admin" does not exist` (a local Postgres answers instead of the container) | set `POSTGRES_HOST_PORT=5433` in `.env` and connect to that port; or stop local Postgres (`sudo systemctl stop postgresql` / `brew services stop postgresql`) or change the port mapping in `docker-compose.yml` |
| `permission denied` on docker socket | you skipped the `usermod -aG docker` step or did not re-login |
| `Cannot connect to the Docker daemon` | the runtime is not running: `colima start` (Colima) or open Docker Desktop / start the service |
| `docker: command not found` or `docker: 'compose' is not a docker command` | the runtime is installed but not the CLI or Compose plugin: `brew install docker docker-compose` and the `ln -sfn` step above (Colima) |
| `release version 21 not supported` | Maven is using an older JDK; check `mvn -version` and `JAVA_HOME` |
| Flyway checksum error after pulling | never edit an applied migration; reset local DB: `docker compose down -v && docker compose up -d db` |
| Apple Silicon image errors | images are multi-arch; make sure your Docker runtime is the arm64 build, not Rosetta-only (Colima: `colima start --arch aarch64`) |

---

## 2. Related tools (pick what you prefer, none is mandatory)

### API client (to try endpoints)
Any of these works with the OpenAPI spec at `http://localhost:8080/v3/api-docs`:
- **Bruno** (git-friendly, offline, collections stored as files): https://www.usebruno.com. Linux: AppImage/snap/deb from the site; macOS: `brew install --cask bruno`.
- Postman, Insomnia, Hoppscotch, HTTPie (`pipx install httpie`), VS Code REST Client, or plain curl.
- Swagger UI at `/swagger-ui.html` needs no install.

If you share a Bruno collection, put it in `docs/api-collections/` and keep secrets out of it.

### Database visualizer
- **DBeaver Community** (free, any OS): `brew install --cask dbeaver-community`, or the Linux package/snap/flatpak.
- pgAdmin, DataGrip (paid), TablePlus, Beekeeper Studio, VS Code PostgreSQL extensions.
- Connection: host `localhost`, port `5432` (or your `POSTGRES_HOST_PORT`), db `rocket_league`, user/password from your `.env`.
- Handy for reading the ER diagram: in DBeaver right-click the schema > View Diagram.

### IDE / editor
IntelliJ IDEA (Community is enough), VS Code with the Java Extension Pack, or Eclipse. Let the IDE import `backend/pom.xml` as a Maven project.

### Quality and productivity
- `jq` for reading JSON in the terminal: `sudo apt install jq` / `brew install jq`.
- `pre-commit`, `shellcheck`, `ruff` or `black` for Python in `migration/`.
- `sqlite3` CLI (and DB Browser for SQLite) to look at the legacy `rocket_ia.db`.
- `gh` (GitHub CLI) for PRs: https://cli.github.com.
- Testcontainers needs only Docker; no extra install. With Colima, point it at the socket: `export DOCKER_HOST=unix://$HOME/.colima/default/docker.sock TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=/var/run/docker.sock`.

### Later phases (not needed today)
- Node.js 20+ and a package manager (npm/pnpm) for `frontend/`.
- Tesseract or access to a vision-LLM API for screenshot extraction (phase 3).
- BakkesMod (Windows, with Rocket League) for replay capture (phase 4).
- Raspberry Pi / cloud CLI tools for deployment experiments.

---

## 3. Commit messages

Format: `<type>: <Subject>` then an optional body.

### Types
| Type | Use for |
|---|---|
| `feat` | a new feature |
| `fix` | a bug fix |
| `refactor` | code restructured; neither fixes a bug nor adds a feature |
| `chore` | miscellaneous changes that touch no source or tests (updating dependencies, `.gitignore`...) |
| `perf` | a refactor aimed at performance |
| `ci` | continuous integration |
| `ops` | operational components: infrastructure, deployment, backup, recovery |
| `build` | build system, build tool, pipeline, dependencies, project version |
| `docs` | documentation (README, `docs/`...) |
| `style` | formatting only: white space, missing semicolons... no change in meaning |
| `revert` | reverts a previous commit |
| `test` | adds missing tests or corrects existing ones |

### Rules for a good message
1. Limit the subject line to 50 characters.
2. Capitalize the subject (the word after the type): `feat: Add ...`.
3. Do not end the subject with a period.
4. Separate the subject from the body with a blank line.
5. Wrap the body at 72 characters.
6. Use the body to explain **what** and **why** (the diff already shows how).
7. Use the imperative mood, as if giving a command: `feat: Add unit tests for user authentication`, not "Added" or "Adds".

Example
```
fix: Return DRAW for tied matches

The match endpoint returned null as the winner when the score was
tied, but the contract says "DRAW". Map the missing winner to DRAW
in the response and add a conformance scenario.
```

Tip: `git config commit.template .gitmessage` shows this cheat sheet in your editor on every commit.

The pull request title follows the same format (`type: Subject`).

## 4. Working agreements
- Branch names: `feat/<task-id>-short-name` (e.g. `feat/a-4-player-profile`).
- Never edit an existing Flyway migration. `V1` was edited in place only while no shared database existed; it is frozen now; add the next number (`V<n+1>__...sql`, after the highest file in `db/migrations`).
- API change = update DTOs, check `/v3/api-docs`, mention it in the PR so frontend can regenerate types.
- Do not commit `.env`, `*.db`, backups, or uploaded images.


## Thursday night: one command

`scripts/session.sh` starts Colima if Docker is down, then the database, API and Discord bot, and waits until the API answers and the bot is connected. It needs the git-ignored `.env` described above and prints no secrets. `scripts/session.sh help` lists everything:

| Command | Does |
|---|---|
| `start` (default) / `stop` / `restart` | Bring everything up (rebuilding images) or down; data stays in Docker volumes. Flag style (`--stop`) works too. |
| `status` / `logs [bot\|backend\|db\|db-backup] [--since 1h]` | What is running; follow a service log. |
| `doctor` | Checks Docker, containers, `.env`, auth (no token 401, read-only reads, read-only cannot write) and the bot connection; says what is wrong. |
| `update` | `git pull --ff-only` on a clean `main`, then restart. |
| `backup` | Database dump now, to `backups/manual/` (git-ignored). The daily backup container keeps running regardless. |
| `rebuild` | Rebuild images without cache, then start. |
| `reset-bot [--yes]` | Clears the bot's saved state (draft pointer, attendance); drafts in the API are kept. |
| `open` | Opens the API docs and the Discord app. |
| `autostart on\|off\|status` | Starts everything at login through a macOS launchd agent (`~/Library/LaunchAgents/com.thursdayrl.session.plist`, generated locally, not in git). |
