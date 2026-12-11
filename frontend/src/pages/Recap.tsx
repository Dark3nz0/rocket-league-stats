import { useState } from "react";
import { Session, SessionRow, SessionPlayer, get } from "../api";
import { Async, Card, Stat, Table, pct, useData } from "../components/ui";

export default function Recap() {
  const list = useData(() => get<SessionRow[]>("/sessions"), []);
  const [picked, setPicked] = useState("");
  return (
    <Async state={list}>{(rows) => {
      const sorted = [...rows].sort((a, b) => b.date.localeCompare(a.date));
      const date = picked || sorted[0]?.date;
      return (
        <>
          <div className="filters">
            <label>Night <select value={date} onChange={(e) => setPicked(e.target.value)}>{sorted.slice(0, 200).map((r) => <option key={r.date}>{r.date}</option>)}</select></label>
          </div>
          {date ? <Night date={date} /> : <p className="muted">No nights yet.</p>}
        </>
      );
    }}</Async>
  );
}

function Night({ date }: { date: string }) {
  const s = useData(() => get<Session>(`/sessions/${date}`), [date]);
  return (
    <Async state={s}>{(n) => (
      <>
        <Card title={`Night of ${n.summary.date}`}>
          <div className="stats">
            <Stat label="matches" value={n.summary.matches} /><Stat label="teams" value={n.summary.teams} /><Stat label="players" value={n.summary.players} />
            <Stat label="roscas" value={n.summary.roscas} /><Stat label="finals" value={n.summary.finals} />
            {n.champion && <Stat label={`champion (${n.champion.titles} titles)`} value={n.champion.name} />}
          </div>
        </Card>
        <div className="grid2">
          {n.best && <Card title="Best of the night"><p><b>{n.best.name}</b>: {n.best.wins} wins, {n.best.losses} losses, {n.best.mvps} MVPs</p>
            <p className="muted">Won most with {n.best.partners.map((p) => `${p.name} (${p.sharedWins})`).join(", ") || "-"}</p></Card>}
          {n.worst && <Card title="Rough night"><p><b>{n.worst.name}</b>: {n.worst.wins} wins, {n.worst.losses} losses, {n.worst.mvps} MVPs</p>
            <p className="muted">Lost most with {n.worst.partners.map((p) => `${p.name} (${p.sharedWins})`).join(", ") || "-"}</p></Card>}
        </div>
        <Card title="Players">
          <Table<SessionPlayer> rows={n.players.filter((p) => !p.bot)} cols={[
            { head: "Player", cell: (p) => p.name, sort: (p) => p.name },
            { head: "W", cell: (p) => p.wins, num: true, sort: (p) => p.wins }, { head: "L", cell: (p) => p.losses, num: true, sort: (p) => p.losses },
            { head: "Win %", cell: (p) => pct(p.matches ? p.wins / p.matches : 0), num: true, sort: (p) => (p.matches ? p.wins / p.matches : 0) },
            { head: "Goals", cell: (p) => p.goals, num: true, sort: (p) => p.goals }, { head: "Assists", cell: (p) => p.assists, num: true, sort: (p) => p.assists },
            { head: "Saves", cell: (p) => p.saves, num: true, sort: (p) => p.saves }, { head: "MVP", cell: (p) => p.mvps, num: true, sort: (p) => p.mvps },
            { head: "Roscas", cell: (p) => p.roscas, num: true, sort: (p) => p.roscas },
          ]} />
        </Card>
      </>
    )}</Async>
  );
}
