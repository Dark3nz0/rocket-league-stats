"""Black-box conformance runner. Knows nothing about the implementation: only BASE_URL.

    BASE_URL=http://localhost:8080 behave conformance/features
"""
import os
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
    context.response = None
    context.headers = {}
    context.json = None
