import { RecordRow, get } from "../api";
import { Async, Card, useData } from "../components/ui";

export default function Records() {
  const data = useData(() => get<RecordRow[]>("/records"), []);
  return (
    <Async state={data}>{(rows) => (
      <div className="grid2">
        {rows.map((r) => (
          <Card key={r.code} title={r.name}>
            <p className="muted">{r.description}</p>
            {r.computed.length ? r.computed.map((c, i) => <p key={i}><b>{c.value}</b> {r.unit} · {c.player} <span className="muted">({c.achievedOn})</span></p>) : <p className="muted">No computed holder.</p>}
            {r.claims.map((c, i) => <p key={i} className="muted">Claimed: {c.value ?? c.text} · {c.holder}{c.achievedOn ? ` (${c.achievedOn})` : ""}</p>)}
          </Card>
        ))}
      </div>
    )}</Async>
  );
}
