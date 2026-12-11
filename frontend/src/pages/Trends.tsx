import { useState } from "react";
import { PeriodRow, get } from "../api";
import { Async, Card, LineChart, Table, pct, useData } from "../components/ui";

export default function Trends() {
  const [type, setType] = useState("WEEK");
  const data = useData(() => get<PeriodRow[]>("/stats/players/periods", { type }), [type]);
  return (
    <Card title="Win rate over time and change against the previous period">
      <div className="filters"><label>Period <select value={type} onChange={(e) => setType(e.target.value)}><option>WEEK</option><option>MONTH</option><option>QUARTER</option></select></label></div>
      <Async state={data}>{(all) => {
        const rows = all.filter((r) => !r.is_bot);
        const labels = [...new Set(rows.map((r) => r.period_start))].sort();
        const recent = labels.slice(-24);
        const total = new Map<string, number>();
        rows.forEach((r) => total.set(r.name, (total.get(r.name) ?? 0) + r.matches_played));
        const top = [...total.entries()].sort((a, b) => b[1] - a[1]).slice(0, 6).map(([n]) => n);
        const series = top.map((name) => ({
          name, values: recent.map((l) => { const r = rows.find((x) => x.name === name && x.period_start === l); return r && r.matches_played ? r.wins / r.matches_played : null; }),
        }));
        const last = labels[labels.length - 1];
        const now = rows.filter((r) => r.period_start === last);
        return (
          <>
            <LineChart labels={recent} series={series} />
            <h2>Latest period ({last}) against the one before</h2>
            <Table<PeriodRow> rows={now} cols={[
              { head: "Player", cell: (r) => r.name, sort: (r) => r.name },
              { head: "Matches", cell: (r) => r.matches_played, num: true, sort: (r) => r.matches_played },
              { head: "Win %", cell: (r) => pct(r.matches_played ? r.wins / r.matches_played : 0), num: true, sort: (r) => (r.matches_played ? r.wins / r.matches_played : 0) },
              { head: "Wins Δ", cell: (r) => <Delta v={r.wins_delta} />, num: true, sort: (r) => r.wins_delta },
              { head: "Goals Δ", cell: (r) => <Delta v={r.goals_delta} />, num: true, sort: (r) => r.goals_delta },
              { head: "Saves Δ", cell: (r) => <Delta v={r.saves_delta} />, num: true, sort: (r) => r.saves_delta },
            ]} />
          </>
        );
      }}</Async>
    </Card>
  );
}

const Delta = ({ v }: { v: number }) => <span className={v > 0 ? "win" : v < 0 ? "loss" : "muted"}>{v > 0 ? `+${v}` : v}</span>;
