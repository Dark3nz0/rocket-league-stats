#!/usr/bin/env python3
"""Keep spec/openapi.json (the REST contract) and the running implementation in sync.

    python spec/tools/openapi.py export  [BASE_URL]   # overwrite spec/openapi.json from a running implementation
    python spec/tools/openapi.py check   [BASE_URL]   # exit 1 when the implementation drifted from the contract

Standard library only. Any implementation that serves its OpenAPI document at /v3/api-docs can be checked;
if yours serves it elsewhere pass the full URL as BASE_URL ending in .json.
"""
import json
import pathlib
import sys
import urllib.request

SPEC = pathlib.Path(__file__).resolve().parent.parent / "openapi.json"


def fetch(base):
    url = base if base.endswith(".json") else base.rstrip("/") + "/v3/api-docs"
    with urllib.request.urlopen(url, timeout=30) as r:
        doc = json.load(r)
    doc["servers"] = [{"url": "/"}]          # the host is not part of the contract
    return doc


def dump(doc):
    return json.dumps(doc, indent=2, sort_keys=True) + "\n"


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "check"
    base = sys.argv[2] if len(sys.argv) > 2 else "http://localhost:8080"
    if cmd not in ("export", "check"):
        sys.exit(__doc__)
    live = dump(fetch(base))
    if cmd == "export":
        SPEC.write_text(live)
        print(f"wrote {SPEC}")
    elif cmd == "check":
        if SPEC.read_text() != live:
            print("DRIFT: running API differs from spec/openapi.json. If the change is intended run "
                  "`python spec/tools/openapi.py export` and commit the result.")
            sys.exit(1)
        print("OpenAPI contract matches")
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
