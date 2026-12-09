"""Thin client for the REST API. Reads use the read-only token, writes the editor token (see docs/discord-bot/COMMANDS.md)."""
import requests


class ApiError(Exception):
    def __init__(self, status, detail):
        super().__init__(detail)
        self.status, self.detail = status, detail


class Api:
    def __init__(self, base, editor_token, readonly_token, session=None):
        self.base = base.rstrip("/")
        self.tokens = {"rw": editor_token, "ro": readonly_token}
        self.http = session or requests.Session()

    def call(self, method, path, role="ro", actor=None, **kw):
        headers = {"Authorization": f"Bearer {self.tokens[role]}"}
        if actor:
            headers["X-Actor"] = actor
        r = self.http.request(method, self.base + "/api/v1" + path, headers=headers, timeout=60, **kw)
        if r.status_code >= 400:
            try:
                body = r.json()
                detail = body.get("detail") or body.get("title") or r.text
                if body.get("errors"):
                    detail += ": " + "; ".join(f"{e.get('field')} {e.get('message')}" for e in body["errors"])
            except ValueError:
                detail = r.text
            raise ApiError(r.status_code, detail)
        return r.json() if r.content else None

    def get(self, path, **params):
        return self.call("GET", path, "ro", params={k: v for k, v in params.items() if v is not None})

    def write(self, method, path, actor, **kw):
        return self.call(method, path, "rw", actor, **kw)
