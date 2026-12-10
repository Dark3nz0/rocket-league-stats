#!/usr/bin/env python3
"""Measure the screenshot reader against a hand-made truth CSV (see conformance/ocr/README.md).
Runs every photo in the CSV through POST /matches/screenshot (needs the stack up with the Claude reader), compares the
draft with the truth, prints per-photo results, cell accuracy, mismatches and the token cost, and discards its drafts.
  scripts/ocr_eval.py [--truth legacy/data/ocr_truth.csv] [--aliases legacy/data/ocr_aliases.csv] [--limit N]
Names are compared after alias mapping (case-insensitive, 0/O/Ø folded). Costs: --price-in/--price-out USD per million tokens."""
import argparse, csv, json, os, re, subprocess, sys, time, urllib.request, uuid
from collections import OrderedDict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CELLS = ["points", "goals", "assists", "saves", "shots"]

def env(key):
    for line in open(os.path.join(ROOT, ".env"), encoding="utf-8"):
        m = re.match(r"\s*%s\s*=\s*(.*?)\s*$" % key, line)
        if m: return m.group(1).strip("'\"")
    return os.environ.get(key, "")

def fold(s):
    return re.sub(r"[^a-z0-9]", "", s.lower().replace("ø", "0").replace("o", "0"))

def load_aliases(path):
    out = {}
    if os.path.exists(path):
        for r in csv.DictReader(open(path, encoding="utf-8")):
            out[fold(r["alias"])] = r["canonical"]
    return out

def canon(name, aliases):
    return aliases.get(fold(name), fold(name))

def post(path, base, token, data=None, body=b"", ctype=None):
    req = urllib.request.Request(base + path, data=body, method="POST")
    req.add_header("Authorization", "Bearer " + token); req.add_header("X-Actor", "script:ocr-eval")
    if ctype: req.add_header("Content-Type", ctype)
    with urllib.request.urlopen(req, timeout=180) as r:
        return json.loads(r.read() or b"{}")

def upload(base, token, path, ref):
    b = uuid.uuid4().hex
    img = open(path, "rb").read()
    body = (f'--{b}\r\nContent-Disposition: form-data; name="file"; filename="{os.path.basename(path)}"\r\n'
            f'Content-Type: image/jpeg\r\n\r\n').encode() + img + f"\r\n--{b}--\r\n".encode()
    return post(f"/api/v1/matches/screenshot?source=SCREENSHOT&externalRef={ref}", base, token, body=body,
                ctype="multipart/form-data; boundary=" + b)

def truthy(v): return str(v).strip().lower() in ("yes", "true", "1", "y")

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--truth", default=os.path.join(ROOT, "legacy/data/ocr_truth.csv"))
    ap.add_argument("--aliases", default=os.path.join(ROOT, "legacy/data/ocr_aliases.csv"))
    ap.add_argument("--shots-dir", default=os.path.join(ROOT, "legacy/data/screenshots"))
    ap.add_argument("--base", default=os.environ.get("BASE_URL", "http://localhost:8080"))
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--reader-cmd", help="local reader instead of the API: a command that takes photo paths and prints "
                    "{path: draft} JSON, e.g. 'ocr-py/.venv/bin/python -m ocr_engine.cli' (run with cwd=ocr-py; no token cost)")
    ap.add_argument("--price-in", type=float, default=3.0, help="USD per million input tokens (assumption, check your plan)")
    ap.add_argument("--price-out", type=float, default=15.0, help="USD per million output tokens (assumption)")
    a = ap.parse_args()
    token = env("APP_ADMIN_TOKEN") or env("APP_SERVICE_TOKEN")
    aliases = load_aliases(a.aliases)
    photos = OrderedDict()
    for r in csv.DictReader(open(a.truth, encoding="utf-8")):
        if r["screenshot"].strip(): photos.setdefault(r["screenshot"].strip(), []).append(r)
    items = list(photos.items())[: a.limit or None]
    since = str(int(time.time()) - 2)
    run = "ocr-eval-%d" % int(time.time())
    tot = dict(photos=0, full=0, head_ok=0, rows_t=0, rows_found=0, cells=0, cells_ok=0, names_ok=0, unread=0)
    problems = []
    local = {}
    if a.reader_cmd:
        import shlex
        paths = [os.path.join(a.shots_dir, s_) for s_, _ in items]
        r = subprocess.run(shlex.split(a.reader_cmd) + paths, capture_output=True, text=True, cwd=os.path.join(ROOT, "ocr-py"))
        try: local = json.loads(r.stdout.strip().splitlines()[-1])
        except Exception: sys.exit("local reader failed:\n" + r.stderr[-1500:])
    for i, (shot, truth) in enumerate(items, 1):
        t0 = truth[0]
        try:
            if a.reader_cmd:
                d = {"draft": local.get(os.path.join(a.shots_dir, shot)) or {}, "readerStatus": "LOCAL"}
            else:
                d = upload(a.base, token, os.path.join(a.shots_dir, shot), f"{run}-{i}")
        except Exception as e:
            problems.append(f"{shot}: upload failed: {e}"); tot["photos"] += 1; tot["unread"] += 1; continue
        draft = d.get("draft") or {}
        if d.get("draftId"):
            try: post(f"/api/v1/matches/drafts/{d['draftId']}/discard", a.base, token)
            except Exception: pass
        tot["photos"] += 1; tot["rows_t"] += len(truth)
        if not draft.get("players"):
            tot["unread"] += 1; tot["cells"] += len(truth) * (len(CELLS) + 2)
            problems.append(f"{shot}: nothing read ({d.get('readerStatus')})"); print(f"[{i}/{len(items)}] {shot} NOTHING READ"); continue
        got = draft["players"]; tot["rows_found"] += len(got)
        bad = []
        if (draft.get("mode") or "").upper() != t0["mode"].upper(): bad.append(f"mode {draft.get('mode')} != {t0['mode']}")
        if str(draft.get("blueScore")) != t0["blue_score"].strip() or str(draft.get("orangeScore")) != t0["orange_score"].strip():
            bad.append(f"score {draft.get('blueScore')}-{draft.get('orangeScore')} != {t0['blue_score']}-{t0['orange_score']}")
        head_ok = not bad
        # went_overtime is typed by hand, the image cannot show it, so it is not compared
        pool = [dict(x) for x in got]
        for tr in truth:
            key = (tr["side"].upper(), canon(tr["player_name"], aliases))
            hit = next((x for x in pool if x["side"].upper() == key[0] and canon(x["playerName"], aliases) == key[1]), None)
            tot["cells"] += len(CELLS) + 2
            if hit is None:
                bad.append(f"missing {key[0]} {tr['player_name']}"); continue
            pool.remove(hit); tot["names_ok"] += 1
            for c in CELLS:
                if str(hit.get(c)) == tr[c].strip(): tot["cells_ok"] += 1
                else: bad.append(f"{tr['player_name']} {c}: read {hit.get(c)} != {tr[c]}")
            for c, tc in (("mvp", "mvp"), ("bot", "bot")):
                if bool(hit.get(c)) == truthy(tr[tc]): tot["cells_ok"] += 1
                else: bad.append(f"{tr['player_name']} {c}: read {bool(hit.get(c))} != {tr[tc]}")
        for x in pool: bad.append(f"extra row {x['side']} {x['playerName']}")
        tot["head_ok"] += head_ok; tot["full"] += not bad
        print(f"[{i}/{len(items)}] {shot} {'OK' if not bad else 'DIFF'}")
        problems += [f"{shot}: {b}" for b in bad]
    # token cost from the backend log
    tin = tout = n = 0
    try:
        r = subprocess.run(["docker", "logs", "--since", since, "rl_backend"], capture_output=True, text=True)
        log = r.stdout + r.stderr
        for m in re.finditer(r"claude vision usage:.*?input_tokens=(\d+).*?output_tokens=(\d+)", log):
            tin += int(m[1]); tout += int(m[2]); n += 1
    except Exception: pass
    cost = tin / 1e6 * a.price_in + tout / 1e6 * a.price_out
    p = tot["photos"] or 1
    print("\n=== RESULT ===")
    print(f"photos {tot['photos']}  fully correct {tot['full']} ({100*tot['full']/p:.0f}%)  header (mode+score) ok {tot['head_ok']} ({100*tot['head_ok']/p:.0f}%)  nothing read {tot['unread']}")
    print(f"rows: truth {tot['rows_t']}, reader found {tot['rows_found']}, matched by side+name {tot['names_ok']}")
    print(f"cells (5 numbers + mvp + bot): {tot['cells_ok']}/{tot['cells']} = {100*tot['cells_ok']/(tot['cells'] or 1):.1f}%")
    print(f"tokens: {n} calls, in {tin}, out {tout}; est. cost ${cost:.3f} at ${a.price_in}/${a.price_out} per M")
    if problems:
        print("\n=== MISMATCHES ===")
        print("\n".join(problems))

main()
