"""Fill the gaps of the SQLite import from the SQL Server backup export (CSV in legacy/data/mssql).

  python import_sqlserver_gap.py [--csv-dir ../legacy/data/mssql] [--dry-run]

The backup keeps, per match: two team rows (goals, win/loss) and one row per player (goals, assists, saves,
MVP, donut, own goals). Player.TeamId points at the team row, so matches can be rebuilt exactly. It has no
sides, points or shots in the 20261204 export; the corrected 20261209 export adds Team.Color (A blue, N orange) and Team.Final. For every session it:
  1. aligns each backup match with a match already in the database (same goals, same humans),
  2. adds the human players the database lacks to an aligned match,
  3. creates the matches that are missing as "lightweight" matches (source LEGACY_SQLSERVER, side by order,
     points and shots 0, marked in notes) and links finals to existing championships.
Idempotent: lightweight matches carry the key `mssql:<date>#<n>` in notes.
"""
import argparse
import collections
import csv
import json
import os

import psycopg2

from migrate_sqlite_to_pg import DEFAULT_DSN, DEFAULT_SQLITE, Issues, Lookups, is_lineup_label, load_hint, resolve_name, TEAM_FIX

ALIAS = {"Pp": "Pepe", "Os": "Ozz", "Vic": "Vict0r03", "Rafita": "Rafa"}


def rd(path, name):
    return list(csv.DictReader(open(os.path.join(path, name + ".csv")), delimiter="|"))


def iv(x):
    return 0 if x in ("NULL", "", None) else int(x)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--csv-dir", default=os.path.join(os.path.dirname(DEFAULT_SQLITE), "mssql"))
    ap.add_argument("--dsn", default=DEFAULT_DSN)
    ap.add_argument("--hint", default=os.path.join(os.path.dirname(DEFAULT_SQLITE), "names_hint.json"))
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    hint = load_hint(args.hint)
    pcat = {r["Id"]: r["Name"].strip() for r in rd(args.csv_dir, "PlayerCat")}
    tcat = {r["Id"]: r["Name"].strip() for r in rd(args.csv_dir, "TeamCat")}
    champs = collections.defaultdict(list)
    for r in rd(args.csv_dir, "Champions"):
        champs[r["ChampionshipDate"]].append(tcat[r["TeamId"]])
    players_by_row = collections.defaultdict(list)
    for r in rd(args.csv_dir, "Player"):
        players_by_row[r["TeamId"]].append(r)
    sessions = collections.defaultdict(lambda: collections.defaultdict(list))
    seen_rows = collections.Counter()
    for r in sorted(rd(args.csv_dir, "Team"), key=lambda r: int(r["Id"])):
        k = (r["MatchDate"], int(r["Match"]))
        # a match number can be reused inside a night: every two team rows are one match
        sessions[r["MatchDate"]][(int(r["Match"]), seen_rows[k] // 2)].append(r)
        seen_rows[k] += 1

    pg = psycopg2.connect(args.dsn)
    cur = pg.cursor()
    cur.execute("SELECT set_config('app.actor', 'etl-sqlserver-gap', true)")
    lk = Lookups(cur)
    issues = Issues(False)
    stats = collections.Counter()

    def person(row):
        raw = pcat[row["PlayerId"]]
        name, bot = resolve_name(ALIAS.get(raw, raw), raw == "Bot", hint)
        return name, bot

    def side_rows(team_row):
        """-> {player name: stats} merging duplicate rows (several generic Bot rows in one team)."""
        out = {}
        for r in players_by_row.get(team_row["Id"], []):
            name, bot = person(r)
            d = out.setdefault(name, {"bot": bot, "goals": 0, "assists": 0, "saves": 0, "own_goals": 0, "mvp": False})
            d["goals"] += iv(r["Goals"]); d["assists"] += iv(r["Assists"]); d["saves"] += iv(r["Saves"])
            d["own_goals"] += iv(r["Autogoals"]); d["mvp"] = d["mvp"] or r["Mvp"] == "1"
        return out

    cur.execute("SELECT id, played_on, blue_score, orange_score, blue_team_id, orange_team_id FROM matches "
                "WHERE ingestion_source <> 'LEGACY_SQLSERVER' ORDER BY played_on, id")
    pg_by_day = collections.defaultdict(list)
    for i, d, b, o, bt, ot in cur.fetchall():
        pg_by_day[d.isoformat()].append({"id": i, "scores": (b, o), "used": False, "teams": {"BLUE": bt, "ORANGE": ot}})
    votes = collections.defaultdict(collections.Counter)   # database team id -> names the backup uses for it
    cur.execute("""SELECT s.match_id, s.side, p.name, p.is_bot FROM match_player_stats s JOIN players p ON p.id = s.player_id""")
    pg_players = collections.defaultdict(lambda: {"BLUE": set(), "ORANGE": set()})
    for mid, side, name, bot in cur.fetchall():
        if not bot:
            pg_players[mid][side].add(name)

    for day in sorted(sessions):
        matches = sessions[day]
        order = sorted(matches)
        for n, key in enumerate(order, 1):
            trows = matches[key]
            if len(trows) != 2:
                issues.add("sqlserver", f"{day}#{key}", "NOT_TWO_TEAMS", f"{len(trows)} team rows")
                continue
            sides = [side_rows(t) for t in trows]
            goals = (iv(trows[0]["Goals"]), iv(trows[1]["Goals"]))
            humans = [{n_ for n_, d in s.items() if not d["bot"]} for s in sides]
            # 1. align with an existing match
            best = None
            for cand in pg_by_day.get(day, []):
                if cand["used"] or sorted(cand["scores"]) != sorted(goals):
                    continue
                pp = pg_players[cand["id"]]
                allpg = pp["BLUE"] | pp["ORANGE"]
                if allpg <= (humans[0] | humans[1]) and (allpg or not (humans[0] | humans[1])):
                    best = cand
                    if allpg == (humans[0] | humans[1]):
                        break
            if best:
                best["used"] = True
                stats["aligned"] += 1
                mid = best["id"]
                pp = pg_players[mid]
                for t, s, h in zip(trows, sides, humans):
                    if h & pp["BLUE"] and not h & pp["ORANGE"]:
                        side = "BLUE"
                    elif h & pp["ORANGE"] and not h & pp["BLUE"]:
                        side = "ORANGE"
                    else:
                        side = "BLUE" if iv(t["Goals"]) == best["scores"][0] else "ORANGE"
                    if not is_lineup_label(tcat[t["TeamId"]]):
                        votes[best["teams"][side]][tcat[t["TeamId"]]] += 1
                    for name in sorted(h - (pp["BLUE"] | pp["ORANGE"])):
                        d = s[name]
                        cur.execute("""INSERT INTO match_player_stats (match_id, player_id, side, points, goals, assists, saves,
                                           shots, own_goals, mvp) VALUES (%s,%s,%s,0,%s,%s,%s,0,%s,%s)
                                       ON CONFLICT DO NOTHING""",
                                    (mid, lk.player(name, False), side, d["goals"], d["assists"], d["saves"], d["own_goals"], d["mvp"]))
                        stats["players_added_to_existing_match"] += 1
                continue
            # 2. lightweight match
            note = f"mssql:{day}#{key[0]}.{key[1]} lightweight: from SQL Server backup; sides, points and shots unknown"
            cur.execute("SELECT 1 FROM matches WHERE notes LIKE %s", (f"mssql:{day}#{key[0]}.{key[1]} %",))
            if cur.fetchone():
                stats["lightweight_already_present"] += 1
                continue
            size = [len(s) for s in sides]
            mode = f"{max(size)}V{max(size)}" if size[0] == size[1] and max(size) else "UNKNOWN"
            is_final = day in champs and key == order[-1]
            team_ids, sid_players = [], []
            for t, s in zip(trows, sides):
                ids = [lk.player(name, d["bot"]) for name, d in s.items()]
                sid_players.append(ids)
                label = tcat[t["TeamId"]]
                tid = None if is_lineup_label(label) else lk.team(label)
                if tid is None:
                    humans_ids = [i for i in ids if i not in lk.bot_ids]
                    tid = lk.roster_team(humans_ids) if humans_ids else None
                team_ids.append(tid)
            cur.execute("""INSERT INTO matches (played_on, game_mode_id, blue_team_id, orange_team_id, blue_score, orange_score,
                               is_final, notes, ingestion_source)
                           VALUES (%s,%s,%s,%s,%s,%s,%s,%s,'LEGACY_SQLSERVER') RETURNING id""",
                        (day, lk.mode(mode), team_ids[0], team_ids[1], goals[0], goals[1],
                         is_final and goals[0] != goals[1], note))
            mid = cur.fetchone()[0]
            stats["lightweight_matches"] += 1
            for side, s, ids in zip(("BLUE", "ORANGE"), sides, sid_players):
                for (name, d), pid in zip(s.items(), ids):
                    cur.execute("""INSERT INTO match_player_stats (match_id, player_id, side, points, goals, assists, saves,
                                       shots, own_goals, mvp) VALUES (%s,%s,%s,0,%s,%s,%s,0,%s,%s)""",
                                (mid, pid, side, d["goals"], d["assists"], d["saves"], d["own_goals"], d["mvp"]))
                    stats["lightweight_player_rows"] += 1
            if is_final and goals[0] != goals[1]:
                winner = 0 if goals[0] > goals[1] else 1
                cur.execute("""UPDATE championships SET match_id = %s
                               WHERE match_id IS NULL AND won_on = %s AND team_id = %s""",
                            (mid, day, team_ids[winner]))
                stats["finals_linked_to_championships"] += cur.rowcount
    # name teams the database knows only by roster with the name the backup (more recent) gives them
    for team_id, c in votes.items():
        if team_id is None:
            continue
        cur.execute("SELECT 1 FROM team_names WHERE team_id = %s", (team_id,))
        if cur.fetchone():
            continue
        name = TEAM_FIX.get(c.most_common(1)[0][0].lower(), c.most_common(1)[0][0])
        cur.execute("SELECT team_id FROM team_names WHERE lower(name) = lower(%s)", (name,))
        other = cur.fetchone()
        if other:
            issues.add("teams", team_id, "BACKUP_NAME_TAKEN", f"{name!r} already names team {other[0]}; left unnamed")
            continue
        cur.execute("INSERT INTO team_names (team_id, name) VALUES (%s,%s)", (team_id, name))
        stats["teams_named_from_backup"] += 1
        print(f"named team {team_id}: {name!r} ({sum(c.values())} matches)")
    # crown the nights the backup lists a champion for and the database has none (winner side of that night's final)
    for day in sorted(champs):
        cur.execute("SELECT 1 FROM championships WHERE won_on BETWEEN %s::date - 3 AND %s::date + 3", (day, day))
        if cur.fetchone():
            continue
        cur.execute("""SELECT m.id, r.winning_side, m.blue_team_id, m.orange_team_id FROM matches m
                       JOIN v_match_results r ON r.id = m.id WHERE m.is_final AND m.played_on = %s
                       ORDER BY m.id DESC LIMIT 1""", (day,))
        fm = cur.fetchone()
        if not fm or fm[1] not in ("BLUE", "ORANGE"):
            issues.add("championships", day, "BACKUP_CHAMPION_NO_FINAL", f"{champs[day]}: no decided final that night")
            continue
        team_id = fm[2] if fm[1] == "BLUE" else fm[3]
        cur.execute("INSERT INTO championships (won_on, team_id, match_id) VALUES (%s,%s,%s) RETURNING id", (day, team_id, fm[0]))
        cid = cur.fetchone()[0]
        cur.execute("""INSERT INTO championship_roster (championship_id, player_id)
                       SELECT %s, s.player_id FROM match_player_stats s JOIN players p ON p.id = s.player_id
                       WHERE s.match_id = %s AND s.side = %s AND NOT p.is_bot ON CONFLICT DO NOTHING""", (cid, fm[0], fm[1]))
        stats["championships_added_from_backup"] += 1
    print(dict(stats))
    print(f"issues: {len(issues.rows)}", issues.rows[:5])
    if args.dry_run:
        pg.rollback()
        print("DRY RUN: rolled back")
    else:
        pg.commit()


if __name__ == "__main__":
    main()
