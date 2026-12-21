// Thin client for the REST API (ADR 0004: the web app calls the API directly, no BFF). Types for the stats endpoints are written
// here because the contract still returns generic objects for them (task BP-4); `npm run gen:types` generates schema.d.ts for the typed ones.
const KEY = "rl.token";

export const getToken = () => localStorage.getItem(KEY) ?? "";
export const setToken = (t: string) => (t ? localStorage.setItem(KEY, t) : localStorage.removeItem(KEY));

export class ApiError extends Error {
  constructor(public status: number, message: string) { super(message); }
}

export async function get<T>(path: string, params: Record<string, string | number | boolean | undefined> = {}): Promise<T> {
  const q = new URLSearchParams();
  for (const [k, v] of Object.entries(params)) if (v !== undefined && v !== "") q.set(k, String(v));
  const token = getToken();
  const r = await fetch(`/api/v1${path}${q.size ? "?" + q : ""}`, { headers: token ? { Authorization: `Bearer ${token}` } : {} });
  if (!r.ok) {
    const hint = r.status === 401 ? "Enter a read-only token (top right) to see the data." : r.status === 403 ? "This token cannot read this." : await r.text();
    throw new ApiError(r.status, hint);
  }
  return r.json() as Promise<T>;
}

export interface PlayerStat {
  playerId: number; name: string; bot: boolean; matchesPlayed: number; wins: number; losses: number; draws: number; winRate: number;
  goals: number; assists: number; saves: number; shots: number; ownGoals: number; mvp: number; roscas: number; superRoscas: number;
  mazapans?: number; comebackWins?: number; championships?: number; avgGoals: number; avgSaves: number; avgMvp: number; avgRoscas: number;
}
export interface TeamStat {
  team_id: number; name: string; has_name: boolean; matches_played: number; wins: number; losses: number; draws: number;
  goals_for: number; goals_against: number; roscas: number; super_roscas: number; mazapans: number; comeback_wins: number; championships: number;
}
export interface Streak { playerId: number; name: string; currentWinStreak: number; currentLossStreak: number; lastWeek: string }
export interface SessionRow { date: string; matches: number; teams: number; players: number; roscas: number; finals: number }
export interface SessionPlayer { playerId: number; name: string; bot: boolean; matches: number; wins: number; losses: number; goals: number; assists: number; saves: number; ownGoals: number; mvps: number; roscas: number }
export interface SessionBest { playerId: number; name: string; wins: number; losses: number; mvps: number; partners: { name: string; sharedWins: number }[] }
export interface Session {
  summary: SessionRow; champion: { teamId: number; name: string; titles: number } | null; best: SessionBest | null; worst: SessionBest | null; players: SessionPlayer[];
}
export interface PeriodRow {
  name: string; player_id: number; is_bot: boolean; period_start: string; matches_played: number; wins: number; losses: number;
  wins_delta: number; goals: number; goals_delta: number; saves: number; saves_delta: number; roscas: number;
}
export interface RecordRow {
  code: string; name: string; description: string; unit: string;
  computed: { player: string; value: number; achievedOn: string }[]; claims: { holder: string; value: number | null; text: string | null; achievedOn: string | null }[];
}
export interface Championship { id: number; wonOn: string; teamId: number; team: string; roster: { playerId: number; name: string }[] }
export interface FinalTeam { team_id: number; name: string; finals_played: number; finals_won: number; finals_lost: number; final_win_rate: number; goals_for: number; goals_against: number; last_final_on: string }
export interface FinalPlayer { player_id: number; name: string; is_bot: boolean; finals_played: number; finals_won: number; final_win_rate: number; mvp: number; goals: number }
export interface PlayerRef { id: number; name: string; active: boolean; bot: boolean }
export interface PlayerMatch { matchId: number; playedOn: string; side: string; result: string; teamGoals: number; opponentGoals: number; goals: number; assists: number; saves: number; mvp: boolean; finalMatch: boolean }
export interface H2H {
  firstId: number; secondId: number; matches: number; firstWins: number; secondWins: number; draws: number;
  firstGoals: number; secondGoals: number; firstRoscas: number; secondRoscas: number; mostFrequentScore: { score: string; times: number } | null;
}
export interface AwardPlayer { playerId: number; name: string; wins: number; losses: number; mvps: number; goals: number }
export interface AwardPartner { playerId: number; name: string; together: number }
export interface Awards { date: string; matches: number; bestPlayer: AwardPlayer | null; bestPartners: AwardPartner[]; worstPlayer: AwardPlayer | null; worstPartners: AwardPartner[] }
