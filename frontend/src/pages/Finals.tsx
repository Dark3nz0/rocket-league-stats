import { Championship, FinalPlayer, FinalTeam, get } from "../api";
import { Async, Card, Table, pct, useData } from "../components/ui";

export default function Finals() {
  const teams = useData(() => get<FinalTeam[]>("/stats/finals/teams"), []);
  const players = useData(() => get<FinalPlayer[]>("/stats/finals/players"), []);
  const champs = useData(() => get<Championship[]>("/championships", { limit: 60 }), []);
  return (
    <>
      <Card title="Trophy shelf (latest championships)">
        <Async state={champs}>{(rows) => (
          <Table<Championship> rows={[...rows].sort((a, b) => b.wonOn.localeCompare(a.wonOn))} cols={[
            { head: "Won on", cell: (c) => c.wonOn }, { head: "Team", cell: (c) => c.team }, { head: "Roster", cell: (c) => c.roster.map((r) => r.name).join(", ") },
          ]} />
        )}</Async>
      </Card>
      <div className="grid2">
        <Card title="Finals by team">
          <Async state={teams}>{(rows) => (
            <Table<FinalTeam> rows={rows} cols={[
              { head: "Team", cell: (t) => t.name, sort: (t) => t.name }, { head: "Played", cell: (t) => t.finals_played, num: true, sort: (t) => t.finals_played },
              { head: "Won", cell: (t) => t.finals_won, num: true, sort: (t) => t.finals_won }, { head: "Win %", cell: (t) => pct(t.final_win_rate), num: true, sort: (t) => t.final_win_rate },
            ]} />
          )}</Async>
        </Card>
        <Card title="Finals by player">
          <Async state={players}>{(rows) => (
            <Table<FinalPlayer> rows={rows.filter((p) => !p.is_bot)} cols={[
              { head: "Player", cell: (p) => p.name, sort: (p) => p.name }, { head: "Played", cell: (p) => p.finals_played, num: true, sort: (p) => p.finals_played },
              { head: "Won", cell: (p) => p.finals_won, num: true, sort: (p) => p.finals_won }, { head: "Win %", cell: (p) => pct(p.final_win_rate), num: true, sort: (p) => p.final_win_rate },
              { head: "MVP", cell: (p) => p.mvp, num: true, sort: (p) => p.mvp },
            ]} />
          )}</Async>
        </Card>
      </div>
    </>
  );
}
