import { useState } from "react";
import { H2H, PlayerRef, get } from "../api";
import { Async, Card, Stat, useData } from "../components/ui";

export default function Versus() {
  const players = useData(() => get<PlayerRef[]>("/players"), []);
  const [a, setA] = useState(""); const [b, setB] = useState("");
  return (
    <Card title="Head to head (players on opposite sides)">
      <Async state={players}>{(ps) => {
        const humans = ps.filter((p) => !p.bot).sort((x, y) => x.name.localeCompare(y.name));
        const first = a || String(humans[0]?.id ?? ""), second = b || String(humans[1]?.id ?? "");
        return (
          <>
            <div className="filters">
              <select value={first} onChange={(e) => setA(e.target.value)}>{humans.map((p) => <option key={p.id} value={p.id}>{p.name}</option>)}</select>
              <span>vs</span>
              <select value={second} onChange={(e) => setB(e.target.value)}>{humans.map((p) => <option key={p.id} value={p.id}>{p.name}</option>)}</select>
            </div>
            {first && second && first !== second ? <Duel a={first} b={second} names={Object.fromEntries(humans.map((p) => [String(p.id), p.name]))} /> : <p className="muted">Pick two different players.</p>}
          </>
        );
      }}</Async>
    </Card>
  );
}

function Duel({ a, b, names }: { a: string; b: string; names: Record<string, string> }) {
  const d = useData(() => get<H2H>("/stats/head-to-head/players", { player1: a, player2: b }), [a, b]);
  return (
    <Async state={d}>{(h) => h.matches === 0 ? <p className="muted">They never played on opposite sides.</p> : (
      <>
        <div className="stats">
          <Stat label="matches" value={h.matches} />
          <Stat label={`${names[a]} wins`} value={h.firstWins} /><Stat label={`${names[b]} wins`} value={h.secondWins} /><Stat label="draws" value={h.draws} />
          <Stat label={`${names[a]} goals`} value={h.firstGoals} /><Stat label={`${names[b]} goals`} value={h.secondGoals} />
          <Stat label={`${names[a]} roscas`} value={h.firstRoscas} /><Stat label={`${names[b]} roscas`} value={h.secondRoscas} />
          {h.mostFrequentScore && <Stat label={`most common score (${h.mostFrequentScore.times}x)`} value={h.mostFrequentScore.score} />}
        </div>
      </>
    )}</Async>
  );
}
