# Conformance suite

Black-box behaviour tests for **any** implementation of the Rocket League Tracker API. It only needs a URL.

```sh
cd conformance
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
./run_isolated.sh                                        # recommended: throwaway database and backend (docker-compose.test.yml, port 18080), removed afterwards
BASE_URL=http://localhost:8080 behave features            # all, against whatever runs on 8080 (the suite WRITES test rows into that database)
BASE_URL=http://localhost:8080 behave features --tags=@BR-FINALS
```

- Needs an empty or non-empty database: scenarios create their own uniquely named data (`{{run}}`) and use
  distinct or random date windows, so reruns and shared databases are fine.
- Auth disabled by default. With auth on, set `API_TOKEN` to the admin token (`APP_ADMIN_TOKEN`); the suite also needs `/admin`.
- `features/auth.feature` (tag `@auth`) checks what each role may do. It needs `TOKEN_VIEWER`, `TOKEN_CAPTURER`, `TOKEN_EDITOR` and `TOKEN_ADMIN` and is skipped unless the server runs with `AUTH_ON=1` (203 scenarios run, 18 skipped). `AUTH_ON=1 ./run_isolated.sh` starts the throwaway stack with auth on and runs all 221; CI runs both.
- Tags map to the business rules in `docs/BLUEPRINT.md` (`@BR-INGEST` = BR-INGEST-*).

## Step vocabulary (port this to use another Gherkin runner)
| Step | Meaning |
|---|---|
| `I send <METHOD> to "<path>"` / `... with JSON` + docstring | HTTP call; `{{name}}` is replaced by remembered values, `{{run}}` by the run id, `{{uid}}` by an id unique to the scenario (use it when a Background creates data) |
| `the response status is <n>` | status code |
| `the response header "<h>" is present` | header exists |
| `the JSON at "<jsonpath>" equals <json literal>` | first match equals value (`"text"`, `3`, `true`) |
| `... is null`, `... exists`, `... does not exist` | presence |
| `... has <n> items`, `... is at least <n>`, `... contains <value>` | counts and membership |
| `I remember the JSON at "<jsonpath>" as "<name>"` | store a value for later steps |

JSONPath filters follow jsonpath-ng: `$[?(@.name=='x' & @.kind=='LOGO')]`.

## Writing a scenario
1. Describe behaviour in business terms; use only the steps above.
2. Use `{{run}}-` in every name you create.
3. Pick a date no other feature uses if you read statistics.
4. Tag the feature with the rule id it proves, and add the rule to `docs/BLUEPRINT.md`.
