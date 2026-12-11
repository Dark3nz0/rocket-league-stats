import { ReactNode, useEffect, useState } from "react";

/** Load something once per dependency change and show loading / error. */
export function useData<T>(load: () => Promise<T>, deps: unknown[]) {
  const [state, set] = useState<{ data?: T; error?: string; loading: boolean }>({ loading: true });
  useEffect(() => {
    let live = true;
    set((s) => ({ ...s, loading: true, error: undefined }));
    load().then((data) => live && set({ data, loading: false }), (e: Error) => live && set({ error: e.message, loading: false }));
    return () => { live = false; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps);
  return state;
}

export function Async<T>({ state, children }: { state: { data?: T; error?: string; loading: boolean }; children: (d: T) => ReactNode }) {
  if (state.error) return <p className="error">{state.error}</p>;
  if (state.loading && !state.data) return <p className="muted">Loading...</p>;
  return <>{state.data !== undefined ? children(state.data) : null}</>;
}

export interface Col<R> { head: string; cell: (r: R) => ReactNode; num?: boolean; sort?: (r: R) => number | string }

export function Table<R>({ rows, cols, empty = "Nothing yet." }: { rows: R[]; cols: Col<R>[]; empty?: string }) {
  const [by, setBy] = useState<number | null>(null);
  const [desc, setDesc] = useState(true);
  if (!rows.length) return <p className="muted">{empty}</p>;
  let shown = rows;
  if (by !== null && cols[by].sort) {
    const f = cols[by].sort!;
    shown = [...rows].sort((a, b) => (f(a) > f(b) ? 1 : f(a) < f(b) ? -1 : 0) * (desc ? -1 : 1));
  }
  return (
    <div className="scroll">
      <table>
        <thead><tr>{cols.map((c, i) => (
          <th key={i} className={c.num ? "num" : ""} onClick={() => c.sort && (setDesc(by === i ? !desc : true), setBy(i))} style={{ cursor: c.sort ? "pointer" : "default" }}>
            {c.head}{by === i ? (desc ? " ↓" : " ↑") : ""}
          </th>))}</tr></thead>
        <tbody>{shown.map((r, ri) => <tr key={ri}>{cols.map((c, i) => <td key={i} className={c.num ? "num" : ""}>{c.cell(r)}</td>)}</tr>)}</tbody>
      </table>
    </div>
  );
}

export const pct = (x: number) => `${(x * 100).toFixed(1)}%`;

export function Card({ title, children }: { title: string; children: ReactNode }) {
  return <section className="card"><h2>{title}</h2>{children}</section>;
}

export function Stat({ label, value }: { label: string; value: ReactNode }) {
  return <div className="stat"><div className="v">{value}</div><div className="l">{label}</div></div>;
}

/** Plain SVG line chart: one series per name, x = category labels. No chart library on purpose. */
export function LineChart({ labels, series }: { labels: string[]; series: { name: string; values: (number | null)[] }[] }) {
  const W = 720, H = 260, P = 34;
  const all = series.flatMap((s) => s.values).filter((v): v is number => v !== null);
  if (!all.length) return <p className="muted">No data.</p>;
  const lo = Math.min(0, ...all), hi = Math.max(...all, lo + 1e-9);
  const x = (i: number) => P + (labels.length === 1 ? 0 : (i * (W - 2 * P)) / (labels.length - 1));
  const y = (v: number) => H - P - ((v - lo) / (hi - lo)) * (H - 2 * P);
  const colors = ["#38bdf8", "#f97316", "#a3e635", "#e879f9", "#facc15", "#f87171", "#2dd4bf", "#c084fc"];
  const tick = Math.max(1, Math.ceil(labels.length / 8));
  return (
    <div>
      <svg viewBox={`0 0 ${W} ${H}`} className="chart" role="img">
        {[0, 0.5, 1].map((t) => <g key={t}><line x1={P} x2={W - P} y1={y(lo + t * (hi - lo))} y2={y(lo + t * (hi - lo))} className="grid" />
          <text x={4} y={y(lo + t * (hi - lo)) + 4} className="axis">{(lo + t * (hi - lo)).toFixed(hi <= 1 ? 2 : 0)}</text></g>)}
        {labels.map((l, i) => i % tick === 0 && <text key={i} x={x(i)} y={H - 10} className="axis" textAnchor="middle">{l.slice(5)}</text>)}
        {series.map((s, si) => {
          const pts = s.values.map((v, i) => (v === null ? null : `${x(i)},${y(v)}`)).filter(Boolean).join(" ");
          return <polyline key={s.name} points={pts} fill="none" stroke={colors[si % colors.length]} strokeWidth={2} />;
        })}
      </svg>
      <div className="legend">{series.map((s, si) => <span key={s.name}><i style={{ background: colors[si % colors.length] }} />{s.name}</span>)}</div>
    </div>
  );
}
