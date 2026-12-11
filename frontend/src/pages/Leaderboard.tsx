import { useState } from "react";
import { Link } from "react-router-dom";
import { PlayerStat, get } from "../api";
import { Async, Card, Table, pct, useData } from "../components/ui";

export default function Leaderboard() {
  const [year, setYear] = useState("");
  const [finalsOnly, setFinalsOnly] = useState(false);
  const [mode, setMode] = useState("");
  const [last, setLast] = useState("");
  const data = useData(() => get<PlayerStat[]>("/stats/players", { year, finalsOnly: finalsOnly || undefined, mode, lastSessions: last }), [year, finalsOnly, mode, last]);
  const thisYear = new Date().getFullYear();
  return (
    <Card title="Leaderboard">
      <div className="filters">
        <label>Year <select value={year} onChange={(e) => setYear(e.target.value)}><option value="">all time</option>{Array.from({ length: thisYear - 2018 }, (_, i) => thisYear - i).map((y) => <option key={y}>{y}</option>)}</select></label>
        <label>Mode <select value={mode} onChange={(e) => setMode(e.target.value)}><option value="">any</option><option>2V2</option><option>3V3</option><option>4V4</option></select></label>
        <label>Last nights <select value={last} onChange={(e) => setLast(e.target.value)}><option value="">all</option><option>4</option><option>8</option><option>12</option></select></label>
        <label><input type="checkbox" checked={finalsOnly} onChange={(e) => setFinalsOnly(e.target.checked)} /> finals only</label>
      </div>
      <Async state={data}>{(rows) => (
        <Table<PlayerStat> rows={rows} cols={[
          { head: "Player", cell: (p) => <Link to={`/player/${p.playerId}`}>{p.name}</Link>, sort: (p) => p.name },
          { head: "Matches", cell: (p) => p.matchesPlayed, num: true, sort: (p) => p.matchesPlayed },
          { head: "Wins", cell: (p) => p.wins, num: true, sort: (p) => p.wins },
          { head: "Win %", cell: (p) => pct(p.winRate), num: true, sort: (p) => p.winRate },
          { head: "Goals", cell: (p) => p.goals, num: true, sort: (p) => p.goals },
          { head: "Assists", cell: (p) => p.assists, num: true, sort: (p) => p.assists },
          { head: "Saves", cell: (p) => p.saves, num: true, sort: (p) => p.saves },
          { head: "MVP", cell: (p) => p.mvp, num: true, sort: (p) => p.mvp },
          { head: "Roscas", cell: (p) => p.roscas, num: true, sort: (p) => p.roscas },
          { head: "Super", cell: (p) => p.superRoscas, num: true, sort: (p) => p.superRoscas },
          { head: "Own goals", cell: (p) => p.ownGoals, num: true, sort: (p) => p.ownGoals },
        ]} />
      )}</Async>
    </Card>
  );
}
