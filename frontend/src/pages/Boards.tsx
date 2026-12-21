import { useRef, useState } from "react";
import { useSearchParams } from "react-router-dom";
import { toPng } from "html-to-image";
import { Awards, PlayerStat, Session, SessionPlayer, SessionRow, Streak, get } from "../api";
import { Async, useData } from "../components/ui";

/** The three classic boards (night summary, this night against the last, all-time), laid out like the old desktop screens so they can be
 *  downloaded as a PNG and pasted in the chat. Bots are left out. */
type Kind = "night" | "compare" | "alltime" | "awards";
const NAMES: Record<Kind, string> = { night: "Night summary", compare: "This night vs last", alltime: "All time", awards: "Night awards" };
/** Not regular players: left off every board for now (also passed to the awards endpoint). Pp is an alias of Pepe, not a separate player. */
const NOT_REGULAR = ["Sofi", "Rodri", "Fabri", "Rafa"];
const regular = (name: string) => !NOT_REGULAR.includes(name);

export default function Boards() {
  const [qs] = useSearchParams();   // ?board=compare opens that board (handy for links and screenshots)
  const [kind, setKind] = useState<Kind>((["night", "compare", "alltime", "awards"] as string[]).includes(qs.get("board") ?? "") ? (qs.get("board") as Kind) : "night");
  const [picked, setPicked] = useState("");
  const nights = useData(() => get<SessionRow[]>("/sessions"), []);
  const board = useRef<HTMLDivElement>(null);
  const download = async () => {
    if (!board.current) return;
    const url = await toPng(board.current, { pixelRatio: 2, backgroundColor: "#f0f0f0", width: board.current.scrollWidth, height: board.current.scrollHeight, style: { overflow: "visible" } });
    const a = document.createElement("a");
    a.href = url; a.download = `board-${kind}${kind === "alltime" ? "" : "-" + picked}.png`; a.click();
  };
  return (
    <Async state={nights}>{(rows) => {
      const dates = rows.map((r) => r.date).sort().reverse();
      const date = picked || dates[0];
      const prev = dates[dates.indexOf(date) + 1];
      return (
        <>
          <div className="filters">
            <label>Board <select value={kind} onChange={(e) => setKind(e.target.value as Kind)}>{(Object.keys(NAMES) as Kind[]).map((k) => <option key={k} value={k}>{NAMES[k]}</option>)}</select></label>
            {kind !== "alltime" && <label>Night <select value={date} onChange={(e) => setPicked(e.target.value)}>{dates.slice(0, 200).map((d) => <option key={d}>{d}</option>)}</select></label>}
            <button onClick={download}>Download PNG</button>
          </div>
          <div ref={board} className="board">
            {kind === "night" && date && <NightBoard date={date} />}
            {kind === "compare" && date && <CompareBoard date={date} prev={prev} />}
            {kind === "alltime" && <AllTimeBoard />}
            {kind === "awards" && date && <AwardsBoard date={date} />}
          </div>
        </>
      );
    }}</Async>
  );
}

function NightBoard({ date }: { date: string }) {
  const s = useData(() => get<Session>(`/sessions/${date}`), [date]);
  return <Async state={s}>{(n) => {
    const ps = n.players.filter((p) => !p.bot && regular(p.name)).sort((a, b) => b.wins - a.wins || b.goals - a.goals);
    return (
      <>
        <dl className="head">
          <dt>Campeon</dt><dd>{n.champion ? n.champion.name : "-"}</dd>
          <dt>Cantidad de Partidos</dt><dd>{n.summary.matches}</dd>
          <dt>Cantidad de Equipos</dt><dd>{n.summary.teams}</dd>
          <dt>Roscas</dt><dd>{n.summary.roscas}</dd>
        </dl>
        <table className="grid">
          <thead><tr>{["nombre", "victorias", "derrotas", "goles", "mvp", "roscas", "asistencias", "salvadas", "autogoles"].map((h) => <th key={h}>{h}</th>)}</tr></thead>
          <tbody>{ps.map((p) => <tr key={p.playerId}><td>{p.name}</td><td>{p.wins}</td><td>{p.losses}</td><td>{p.goals}</td><td>{p.mvps}</td><td>{p.roscas}</td><td>{p.assists}</td><td>{p.saves}</td><td>{p.ownGoals}</td></tr>)}</tbody>
        </table>
      </>
    );
  }}</Async>;
}

type Metric = { label: string; get: (p: SessionPlayer) => number; better: "up" | "down" | "none" };
const METRICS: Metric[] = [
  { label: "Ganados", get: (p) => p.wins, better: "up" }, { label: "Perdidos", get: (p) => p.losses, better: "down" },
  { label: "Goles", get: (p) => p.goals, better: "up" }, { label: "MVP", get: (p) => p.mvps, better: "up" },
  { label: "Donas", get: (p) => p.roscas, better: "down" }, { label: "Asistencias", get: (p) => p.assists, better: "up" },
  { label: "Salvadas", get: (p) => p.saves, better: "up" }, { label: "Autogoles", get: (p) => p.ownGoals, better: "down" },
];
/** green = better than the other night, red = worse, none = equal. */
export function shade(a: number, b: number, better: Metric["better"]): "g" | "r" | "" {
  if (a === b || better === "none") return "";
  return (a > b) === (better === "up") ? "g" : "r";
}

function CompareBoard({ date, prev }: { date: string; prev?: string }) {
  const now = useData(() => get<Session>(`/sessions/${date}`), [date]);
  const old = useData(() => (prev ? get<Session>(`/sessions/${prev}`) : Promise.resolve(null)), [prev]);
  return <Async state={now}>{(n) => <Async state={old}>{(o) => {
    const before = new Map((o?.players ?? []).map((p) => [p.playerId, p]));
    const ps = n.players.filter((p) => !p.bot && regular(p.name)).sort((a, b) => a.name.localeCompare(b.name));
    return (
      <>
        <p className="cap">Actual: {date} &nbsp; Pasada: {prev ?? "sin noche anterior"}</p>
        <div className="cards">{ps.map((p) => {
          const q = before.get(p.playerId);
          return (
            <table key={p.playerId} className="grid card2">
              <thead><tr><th>{p.name}</th><th>Actual</th><th>Pasada</th></tr></thead>
              <tbody>{METRICS.map((m) => {
                const a = m.get(p), b = q ? m.get(q) : undefined;
                return <tr key={m.label}><td>{m.label}</td><td className={b === undefined ? "" : shade(a, b, m.better)}>{a}</td><td className={b === undefined ? "" : shade(b, a, m.better)}>{b ?? "-"}</td></tr>;
              })}</tbody>
            </table>
          );
        })}</div>
      </>
    );
  }}</Async>}</Async>;
}

function AllTimeBoard() {
  const players = useData(() => get<PlayerStat[]>("/stats/players"), []);
  const streaks = useData(() => get<Streak[]>("/stats/players/streaks"), []);
  return <Async state={players}>{(ps) => <Async state={streaks}>{(ss) => {
    const st = new Map(ss.map((s) => [s.playerId, s]));
    const rows = ps.filter((p) => !p.bot && regular(p.name)).sort((a, b) => b.wins - a.wins);
    const f = (x: number, d = 3) => x.toFixed(d);
    return (
      <table className="grid">
        <thead><tr>{["Nombre", "PJ", "Victorias", "Derrotas", "Goles", "Asistencia", "Salvadas", "Autogoles", "MVP", "Roscas", "WR", "PMDRosc", "PMDMVP", "PMDGoles", "Campeonatos", "RachaGan", "RachaPer"].map((h) => <th key={h}>{h}</th>)}</tr></thead>
        <tbody>{rows.map((p) => {
          const s = st.get(p.playerId);
          return <tr key={p.playerId}><td>{p.name}</td><td>{p.matchesPlayed}</td><td>{p.wins}</td><td>{p.losses}</td><td>{p.goals}</td><td>{p.assists}</td><td>{p.saves}</td><td>{p.ownGoals}</td><td>{p.mvp}</td><td>{p.roscas}</td><td>{f(p.winRate * 100, 2)}</td><td>{f(p.avgRoscas)}</td><td>{f(p.avgMvp)}</td><td>{f(p.avgGoals)}</td><td>{p.championships ?? 0}</td><td>{s?.currentWinStreak ?? 0}</td><td>{s?.currentLossStreak ?? 0}</td></tr>;
        })}</tbody>
      </table>
    );
  }}</Async>}</Async>;
}

function AwardsBoard({ date }: { date: string }) {
  const a = useData(() => get<Awards>(`/sessions/${date}/awards`, { exclude: NOT_REGULAR.join(",") }), [date]);
  return <Async state={a}>{(w) => {
    const cell = (title: string, who?: string | null, note?: string | null) => (
      <div className="award"><div className="t">{title}</div><div className="n">{who ?? "-"}</div>{note && <div className="s">{note}</div>}</div>
    );
    const b = w.bestPlayer, x = w.worstPlayer;
    return (
      <>
        <p className="cap">Noche {date} &nbsp; {w.matches} partidos</p>
        <div className="awards">
          {cell("Mejor Jugador", b?.name, b && `${b.wins} victorias, ${b.mvps} MVP`)}
          {cell("Mejor Compañero del mejor jugador", w.bestPartners[0]?.name, w.bestPartners[0] && `${w.bestPartners[0].together} victorias juntos`)}
          {cell("Tercer jugador que hizo lucir bien", w.bestPartners[1]?.name, w.bestPartners[1] && `${w.bestPartners[1].together} victorias juntos`)}
          {cell("Peor Jugador", x?.name, x && `${x.wins} victorias, ${x.mvps} MVP`)}
          {cell("Jugador arrastrado por el peor jugador", w.worstPartners[0]?.name, w.worstPartners[0] && `${w.worstPartners[0].together} derrotas juntos`)}
          {cell("Tercer jugador que no hizo nada", w.worstPartners[1]?.name, w.worstPartners[1] && `${w.worstPartners[1].together} derrotas juntos`)}
        </div>
      </>
    );
  }}</Async>;
}
