"""Black-box conformance runner. Knows nothing about the implementation: only BASE_URL.

    BASE_URL=http://localhost:8080 behave conformance/features
"""
import datetime
import os
import random
import uuid

import requests


def before_all(context):
    context.base_url = os.getenv("BASE_URL", "http://localhost:8080").rstrip("/")
    # unique per run so scenarios can share one database without touching each other's data
    context.run_id = uuid.uuid4().hex[:8]
    context.http = requests.Session()
    token = os.getenv("API_TOKEN")
    if token:
        context.http.headers["Authorization"] = f"Bearer {token}"


def before_scenario(context, scenario):
    # run = same for the whole run; uid = new for every scenario (use it with Background so each scenario gets fresh data)
    context.vars = {"run": context.run_id, "uid": uuid.uuid4().hex[:8]}
    # day, day2, day3: random distinct dates in 1900-1999 and 2033-2099 (the API accepts 1900..2100; fixed scenario data uses 2000-2032), so scenarios that need a free session date (one final per date) never collide
    years = list(range(1900, 2000)) + list(range(2033, 2100))
    context.vars["year"] = random.choice(years)   # a whole year to itself, for scenarios that filter by year
    for name in ("day", "day2", "day3"):
        context.vars[name] = (datetime.date(random.choice(years), 1, 1) + datetime.timedelta(days=random.randrange(365))).isoformat()
    for role in ("viewer", "capturer", "editor", "admin"):
        context.vars["token_" + role] = os.getenv("TOKEN_" + role.upper(), "")
    if "auth" in scenario.effective_tags and os.getenv("AUTH_ON") != "1":
        scenario.skip("needs a server started with authentication on (AUTH_ON=1)")
    context.response = None
    context.headers = {}
    context.json = None
