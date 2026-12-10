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


def _pools():
    """Dates the API accepts are years 1900..2100; 2000-2032 hold fixed scenario data and are never drawn. A run with auth on and
    a run with auth off share one CI database, so each draws from its own block of years."""
    block = range(1900, 2000) if os.getenv("AUTH_ON") == "1" else range(2033, 2100)
    years = list(block)
    year_pool, day_years = years[:30], years[30:]            # whole years for {{year}}, the rest for single days
    days = [datetime.date(y, 1, 1) + datetime.timedelta(days=d) for y in day_years for d in range(365)]
    random.shuffle(year_pool)
    random.shuffle(days)
    return year_pool, days


_YEARS, _DAYS = _pools()


class Fresh(dict):
    """{{year}} and {{day}}, {{day2}}, {{day3}} resolve on first use to a value nobody else in this run has used."""
    def __missing__(self, key):
        if key == "year":
            self[key] = _YEARS.pop()
        elif key in ("day", "day2", "day3"):
            self[key] = _DAYS.pop().isoformat()
        else:
            raise KeyError(key)
        return self[key]


def before_scenario(context, scenario):
    # run = same for the whole run; uid = new for every scenario (use it with Background so each scenario gets fresh data)
    context.vars = {"run": context.run_id, "uid": uuid.uuid4().hex[:8]}
    # day, day2, day3 and year are handed out lazily and never twice in one run (see Fresh below), so scenarios that need a free
    # session date (one final per date) or a whole year to themselves never collide.
    context.vars = Fresh(context.vars)
    for role in ("viewer", "capturer", "editor", "admin"):
        context.vars["token_" + role] = os.getenv("TOKEN_" + role.upper(), "")
    if "auth" in scenario.effective_tags and os.getenv("AUTH_ON") != "1":
        scenario.skip("needs a server started with authentication on (AUTH_ON=1)")
    context.response = None
    context.headers = {}
    context.json = None
