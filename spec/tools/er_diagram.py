"""Generate the Mermaid ER diagram (tables, columns, keys, relationships) from db/migrations/*.sql.

  python spec/tools/er_diagram.py > docs/ER-DIAGRAM.md.body     (docs/ER-DIAGRAM.md wraps it)
Reads only CREATE TABLE statements, so it never drifts from the schema.
"""
import glob
import re
import sys

KW = ("CONSTRAINT", "PRIMARY", "UNIQUE", "CHECK", "EXCLUDE", "FOREIGN")


def split_top(body):
    parts, depth, cur = [], 0, ""
    for ch in body:
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append(cur.strip())
            cur = ""
        else:
            cur += ch
    if cur.strip():
        parts.append(cur.strip())
    return parts


def main():
    sql = "\n".join(open(f).read() for f in sorted(glob.glob("db/migrations/*.sql")))
    sql = re.sub(r"--[^\n]*", "", sql)
    tables, rels = {}, []
    for m in re.finditer(r"CREATE TABLE (\w+) \(", sql):
        i, depth = m.end(), 1
        while depth:
            depth += {"(": 1, ")": -1}.get(sql[i], 0)
            i += 1
        name, cols, pk = m.group(1), [], set()
        parts = split_top(sql[m.end():i - 1])
        for p in parts:
            if p.upper().startswith("PRIMARY KEY"):
                pk |= set(re.findall(r"\w+", p[p.index("(") + 1:p.index(")")]))
        for p in parts:
            first = p.split()[0]
            if first.upper() in KW:
                fk = re.match(r"FOREIGN KEY \((\w+)\) REFERENCES (\w+)", p, re.I)
                if fk:
                    rels.append((name, fk.group(2), fk.group(1)))
                continue
            typ = re.sub(r"\(.*?\)", "", p.split()[1]).lower()
            marks = []
            if "PRIMARY KEY" in p.upper() or first in pk:
                marks.append("PK")
            ref = re.search(r"REFERENCES (\w+)", p)
            if ref:
                marks.append("FK")
                rels.append((name, ref.group(1), first))
            cols.append((typ, first, marks))
        tables[name] = cols
    out = ["erDiagram"]
    seen = set()
    for child, parent, col in rels:
        if (child, parent, col) in seen or parent not in tables:
            continue
        seen.add((child, parent, col))
        out.append(f'    {parent} ||--o{{ {child} : "{col}"')
    for t, cols in tables.items():
        out.append(f"    {t} {{")
        for typ, c, marks in cols:
            out.append(f"        {typ} {c}" + (f" {','.join(marks)}" if marks else ""))
        out.append("    }")
    print("\n".join(out))


if __name__ == "__main__":
    sys.exit(main())
