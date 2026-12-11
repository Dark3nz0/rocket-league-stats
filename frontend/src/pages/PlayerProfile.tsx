import { useNavigate, useParams } from "react-router-dom";
import { PlayerMatch, PlayerRef, PlayerStat, get } from "../api";
import { Async, Card, LineChart, Stat, Table, pct, useData } from "../components/ui";

export default function PlayerProfile() {
  const { id } = useParams();
  const nav = useNavigate();
  const players = useData(() => get<PlayerRef[]>("/players"), []);
  return (
    <>
      <Async state={players}>{(ps) => (
        <div className="filters">
          <label>Player <select value={id ?? ""} onChange={(e) => nav(`/player/${e.target.value}`)}>
            <option value="">choose...</option>
            {ps.filter((p) => !p.bot).sort((a, b) => a.name.localeCompare(b.name)).map((p) => <option key={p.id} value={p.id}>{p.name}</option>)}
          </select></label>
        </div>
      )}</Async>
      {id ? <Profile id={id} /> : <p className="muted">Choose a player.</p>}
    </>
  );
}

function Profile({ id }: { id: string }) {
  const stats = useData(() => get<PlayerStat[]>("/stats/players", { bots: "INCLUDE" }), []);
  const matches = useData(() => get<PlayerMatch[]>(`/players/${id}/matches`, { size: 60 }), [id]);
  return (
    <>
      <Async state={stats}>{(rows) => {
        const s = rows.find((r) => String(r.playerId) === id);
        return s ? (
          <Card title={s.name}>
            <div className="stats">
              <Stat label="matches" value={s.matchesPlayed} /><Stat label="win rate" value={pct(s.winRate)} /><Stat label="goals" value={s.goals} />
              <Stat label="assists" value={s.assists} /><Stat label="saves" value={s.saves} /><Stat label="MVPs" value={s.mvp} />
              <Stat label="roscas" value={s.roscas} /><Stat label="super roscas" value={s.superRoscas} /><Stat label="own goals" value={s.ownGoals} />
            </div>
          </Card>
        ) : <p className="muted">No stats for this player.</p>;
      }}</Async>
      <Async state={matches}>{(ms) => {
        const ordered = [...ms].sort((a, b) => a.playedOn.localeCompare(b.playedOn) || a.matchId - b.matchId);
        let wins = 0;
        const rolling = ordered.map((m, i) => { wins += m.result === "WIN" ? 1 : 0; return wins / (i + 1); });
        return (
          <>
            <Card title="Win rate across the last matches shown"><LineChart labels={ordered.map((m) => m.playedOn)} series={[{ name: "win rate", values: rolling }]} /></Card>
            <Card title="Recent matches">
              <Table<PlayerMatch> rows={[...ordered].reverse()} cols={[
                { head: "Date", cell: (m) => m.playedOn }, { head: "Side", cell: (m) => m.side },
                { head: "Result", cell: (m) => <span className={m.result === "WIN" ? "win" : m.result === "LOSS" ? "loss" : ""}>{m.result}</span> },
                { head: "Score", cell: (m) => `${m.teamGoals}-${m.opponentGoals}`, num: true },
                { head: "G", cell: (m) => m.goals, num: true }, { head: "A", cell: (m) => m.assists, num: true }, { head: "S", cell: (m) => m.saves, num: true },
                { head: "", cell: (m) => `${m.mvp ? "MVP " : ""}${m.finalMatch ? "FINAL" : ""}` },
              ]} />
            </Card>
          </>
        );
      }}</Async>
    </>
  );
}
