"""Generic HTTP/JSON steps (keyword-agnostic: Given/When/Then/And all work). Features describe behaviour only through these, so any runner
(behave, Cucumber-JVM, Reqnroll, godog...) can execute the same .feature files by implementing
the same small step vocabulary. See conformance/README.md."""
import json
import re

from behave import step
from jsonpath_ng.ext import parse as jsonpath


def subst(context, text):
    """{{name}} -> value remembered earlier (or {{run}})."""
    return re.sub(r"\{\{(\w+)\}\}", lambda m: str(context.vars[m.group(1)]), text)


def literal(context, raw):
    raw = subst(context, raw.strip())
    try:
        return json.loads(raw)
    except ValueError:
        return raw


def find(context, path):
    return [m.value for m in jsonpath(subst(context, path)).find(context.json)]


@step('I send {method} to "{path}"')
def send(context, method, path):
    _send(context, method, path, None)


@step('I send {method} to "{path}" with JSON')
def send_json(context, method, path):
    _send(context, method, path, json.loads(subst(context, context.text)))


@step('I post the raw body "{body}" to "{path}" as "{ctype}"')
def send_raw(context, body, path, ctype):
    """For bodies that are not valid JSON on purpose."""
    context.response = context.http.post(
        context.base_url + subst(context, path), data=subst(context, body).encode(),
        headers={**context.headers, "Content-Type": ctype}, allow_redirects=False)
    try:
        context.json = context.response.json()
    except ValueError:
        context.json = None


def _sample_file(kind):
    """(bytes, content type) for the upload scenarios. Real signatures, tiny bodies."""
    png = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64
    if kind == "png": return png, "image/png"
    if kind == "jpeg": return b"\xff\xd8\xff\xe0" + b"\x00" * 64, "image/jpeg"
    if kind == "webp": return b"RIFF\x00\x00\x00\x00WEBP" + b"\x00" * 64, "image/webp"
    if kind == "fake png": return b"this is not an image at all", "image/png"
    if kind == "text": return b"hello", "text/plain"
    if kind == "gif": return b"GIF89a" + b"\x00" * 64, "image/gif"
    if kind == "empty": return b"", "image/png"
    if kind == "huge": return png + b"\x00" * (11 * 1024 * 1024), "image/png"
    raise AssertionError(f"unknown sample file {kind!r}")


@step('I upload a {kind} file to "{path}"')
def upload_sample(context, kind, path):
    data, ctype = _sample_file(kind)
    context.response = context.http.post(context.base_url + subst(context, path), headers=context.headers,
                                         files={"file": (f"{context.vars['uid']}.bin", data, ctype)}, allow_redirects=False)
    try:
        context.json = context.response.json()
    except ValueError:
        context.json = None


@step('I set the request header "{name}" to "{value}"')
def set_header(context, name, value):
    """Applies to every following request of this scenario."""
    context.headers[name] = subst(context, value)


def _send(context, method, path, body):
    context.response = context.http.request(
        method, context.base_url + subst(context, path), json=body, allow_redirects=False,
        headers=context.headers)
    try:
        context.json = context.response.json()
    except ValueError:
        context.json = None


@step("the response status is {code:d}")
def status(context, code):
    assert context.response.status_code == code, \
        f"expected {code}, got {context.response.status_code}: {context.response.text[:300]}"


@step('the response is a problem document')
def problem_document(context):
    """RFC 9457: content type application/problem+json and status/title/instance filled, status equal to the HTTP status."""
    ctype = context.response.headers.get("Content-Type", "")
    assert ctype.startswith("application/problem+json"), f"content type {ctype!r}: {context.response.text[:200]}"
    body = context.json
    assert isinstance(body, dict), f"not an object: {body!r}"
    assert body.get("status") == context.response.status_code, f"status field {body.get('status')!r}"
    assert body.get("title"), f"no title in {body!r}"
    assert "instance" in body, f"no instance in {body!r}"


@step('the response header "{name}" is present')
def header_present(context, name):
    assert name in context.response.headers, f"missing header {name}"


@step('the JSON at "{path}" equals {value}')
def json_equals(context, path, value):
    found = find(context, path)
    assert found, f"nothing at {path} in {json.dumps(context.json)[:400]}"
    expected = literal(context, value)
    assert found[0] == expected, f"{path}: expected {expected!r}, got {found[0]!r}"


@step('the JSON at "{path}" is null')
def json_null(context, path):
    found = find(context, path)
    assert found and found[0] is None, f"{path}: expected null, got {found!r}"


@step('the JSON at "{path}" exists')
def json_exists(context, path):
    assert find(context, path), f"nothing at {path}"


@step('the JSON at "{path}" does not exist')
def json_missing(context, path):
    assert not find(context, path), f"unexpected value at {path}: {find(context, path)!r}"


@step('the JSON at "{path}" has {count:d} items')
def json_count(context, path, count):
    found = find(context, path)
    n = len(found[0]) if len(found) == 1 and isinstance(found[0], list) else len(found)
    assert n == count, f"{path}: expected {count} items, got {n}"


@step('the JSON at "{path}" is at least {minimum:d}')
def json_min(context, path, minimum):
    found = find(context, path)
    assert found and found[0] >= minimum, f"{path}: expected >= {minimum}, got {found!r}"


@step('the JSON at "{path}" contains {value}')
def json_contains(context, path, value):
    found = find(context, path)
    expected = literal(context, value)
    haystack = found[0] if len(found) == 1 and isinstance(found[0], (list, str)) else found
    assert expected in haystack, f"{path}: {expected!r} not in {haystack!r}"


@step('I remember the JSON at "{path}" as "{name}"')
def remember(context, path, name):
    found = find(context, path)
    assert found, f"nothing at {path} to remember"
    context.vars[name] = found[0]
