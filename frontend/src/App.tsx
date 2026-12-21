import { NavLink, Navigate, Route, Routes } from "react-router-dom";
import TokenBox from "./components/TokenBox";
import Recap from "./pages/Recap";
import Leaderboard from "./pages/Leaderboard";
import Streaks from "./pages/Streaks";
import Versus from "./pages/Versus";
import Teams from "./pages/Teams";
import Trends from "./pages/Trends";
import Records from "./pages/Records";
import Finals from "./pages/Finals";
import PlayerProfile from "./pages/PlayerProfile";
import Bots from "./pages/Bots";
import Boards from "./pages/Boards";

const links: [string, string][] = [
  ["/recap", "Night recap"], ["/leaderboard", "Leaderboard"], ["/streaks", "Streaks"], ["/trends", "Trends"], ["/versus", "Head to head"],
  ["/teams", "Teams"], ["/finals", "Finals & trophies"], ["/records", "Records"], ["/player", "Player"], ["/bots", "Bots"], ["/boards", "Boards"],
];

export default function App() {
  return (
    <>
      <header>
        <h1>Rocket League Thursdays</h1>
        <nav>{links.map(([to, label]) => <NavLink key={to} to={to} className={({ isActive }) => (isActive ? "active" : "")}>{label}</NavLink>)}</nav>
        <TokenBox />
      </header>
      <main>
        <Routes>
          <Route path="/" element={<Navigate to="/recap" replace />} />
          <Route path="/recap" element={<Recap />} />
          <Route path="/leaderboard" element={<Leaderboard />} />
          <Route path="/streaks" element={<Streaks />} />
          <Route path="/trends" element={<Trends />} />
          <Route path="/versus" element={<Versus />} />
          <Route path="/teams" element={<Teams />} />
          <Route path="/finals" element={<Finals />} />
          <Route path="/records" element={<Records />} />
          <Route path="/player" element={<PlayerProfile />} />
          <Route path="/player/:id" element={<PlayerProfile />} />
          <Route path="/bots" element={<Bots />} />
          <Route path="/boards" element={<Boards />} />
        </Routes>
      </main>
    </>
  );
}
