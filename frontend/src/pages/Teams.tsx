import { useState } from "react";
import { TeamStat, get } from "../api";
import { Async, Card, Table, pct, useData } from "../components/ui";

export default function Teams() {
  const [year, setYear] = useState("");
  const [finalsOnly, setFinalsOnly] = useState(false);
  const data = useData(() => get<TeamStat[]>("/stats/teams", { year, finalsOnly: finalsOnly || undefined }), [year, finalsOnly]);
  const thisYear = new Date().getFullYear();
  return (
    <Card title="Team standings">
      <div className="filters">
        <label>Year <select value={year} onChange={(e) => setYear(e.target.value)}><option value="">all time</option>{Array.from({ length: thisYear - 2018 }, (_, i) => thisYear - i).map((y) => <option key={y}>{y}</option>)}</select></label>
        <label><input type="checkbox" checked={finalsOnly} onChange={(e) => setFinalsOnly(e.target.checked)} /> finals only</label>
      </div>
      <Async state={data}>{(rows) => (
        <Table<TeamStat> rows={rows.filter((t) => t.matches_played >= 5)} cols={[
          { head: "Team", cell: (t) => t.name, sort: (t) => t.name },
          { head: "Matches", cell: (t) => t.matches_played, num: true, sort: (t) => t.matches_played },
          { head: "Wins", cell: (t) => t.wins, num: true, sort: (t) => t.wins },
          { head: "Win %", cell: (t) => pct(t.matches_played ? t.wins / t.matches_played : 0), num: true, sort: (t) => (t.matches_played ? t.wins / t.matches_played : 0) },
          { head: "GF", cell: (t) => t.goals_for, num: true, sort: (t) => t.goals_for }, { head: "GA", cell: (t) => t.goals_against, num: true, sort: (t) => t.goals_against },
          { head: "Roscas", cell: (t) => t.roscas, num: true, sort: (t) => t.roscas }, { head: "Mazapanes", cell: (t) => t.mazapans, num: true, sort: (t) => t.mazapans },
          { head: "Titles", cell: (t) => t.championships, num: true, sort: (t) => t.championships },
        ]} empty="No teams with 5 or more matches." />
      )}</Async>
      <p className="muted">Teams with fewer than 5 matches are hidden.</p>
    </Card>
  );
}
