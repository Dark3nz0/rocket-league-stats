import { useState } from "react";
import { getToken, setToken } from "../api";

/** The role comes from the token (ADR 0004). A read-only token is enough for the dashboards. Stored only in this browser. */
export default function TokenBox() {
  const [t, setT] = useState(getToken());
  const [open, setOpen] = useState(!getToken());
  return (
    <div className="token">
      {open ? (
        <form onSubmit={(e) => { e.preventDefault(); setToken(t.trim()); location.reload(); }}>
          <input type="password" placeholder="read-only token" value={t} onChange={(e) => setT(e.target.value)} />
          <button type="submit">Use</button>
        </form>
      ) : <button onClick={() => setOpen(true)}>Token ✓</button>}
    </div>
  );
}
