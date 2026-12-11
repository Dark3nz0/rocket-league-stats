import { PlayerStat, get } from "../api";
import { Async, Card, Table, pct, useData } from "../components/ui";

export default function Bots() {
  const data = useData(() => get<PlayerStat[]>("/stats/players", { bots: "ONLY" }), []);
  return (
    <Card title="Bots (hidden everywhere else)">
      <Async state={data}>{(rows) => (
        <Table<PlayerStat> rows={rows} cols={[
          { head: "Bot", cell: (p) => p.name, sort: (p) => p.name }, { head: "Matches", cell: (p) => p.matchesPlayed, num: true, sort: (p) => p.matchesPlayed },
          { head: "Wins", cell: (p) => p.wins, num: true, sort: (p) => p.wins }, { head: "Win %", cell: (p) => pct(p.winRate), num: true, sort: (p) => p.winRate },
          { head: "Goals", cell: (p) => p.goals, num: true, sort: (p) => p.goals }, { head: "MVP", cell: (p) => p.mvp, num: true, sort: (p) => p.mvp },
        ]} empty="No bot matches recorded." />
      )}</Async>
    </Card>
  );
}
