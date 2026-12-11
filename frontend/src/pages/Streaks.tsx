import { Streak, get } from "../api";
import { Async, Card, Table, useData } from "../components/ui";

export default function Streaks() {
  const data = useData(() => get<Streak[]>("/stats/players/streaks"), []);
  return (
    <Async state={data}>{(rows) => (
      <div className="grid2">
        <Card title="Winning streaks (championship weeks)">
          <Table<Streak> rows={rows.filter((r) => r.currentWinStreak > 0).sort((a, b) => b.currentWinStreak - a.currentWinStreak)} cols={[
            { head: "Player", cell: (r) => r.name }, { head: "Weeks", cell: (r) => r.currentWinStreak, num: true }, { head: "Last week", cell: (r) => r.lastWeek },
          ]} empty="Nobody is on a winning streak." />
        </Card>
        <Card title="Losing streaks">
          <Table<Streak> rows={rows.filter((r) => r.currentLossStreak > 0).sort((a, b) => b.currentLossStreak - a.currentLossStreak)} cols={[
            { head: "Player", cell: (r) => r.name }, { head: "Weeks", cell: (r) => r.currentLossStreak, num: true }, { head: "Last week", cell: (r) => r.lastWeek },
          ]} empty="Nobody is on a losing streak." />
        </Card>
      </div>
    )}</Async>
  );
}
