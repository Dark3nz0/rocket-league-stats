# frontend: dashboards (React + TypeScript + Vite)

One web app (ADR 0004). This first version has the **Dashboards** area, read-only, built from the API that already exists:
night recap, leaderboard (year, mode, last nights, finals only), streaks, trends (win rate over time and change against the previous period),
head to head (players), team standings, finals and trophy shelf, records, player profile and the bots page.
The Capture and Admin areas (roles CAPTURER and ADMIN) are later tasks (F-4, F-8, F-9); capture is done in Discord today.

## Run it

```sh
cd frontend
npm install
npm run dev            # http://localhost:5173, /api is proxied to http://localhost:8080 (API_URL changes it)
npm run build          # type check + production build in dist/
```

With auth on, paste a **read-only token** in the box at the top right (stored only in this browser). For development you can start with
`DEV_TOKEN=<read-only token> npm run dev` and the dev proxy adds it for you (never use this for a build you share).

## How it talks to the API

`src/api.ts` is a thin `fetch` client. The stats endpoints still return generic objects in `spec/openapi.json` (task BP-4), so their
response types are written by hand there; `npm run gen:types` generates `src/api/schema.d.ts` from the contract for the typed ones.
No chart library: `LineChart` in `src/components/ui.tsx` is plain SVG.

## Not done yet

installable PWA manifest, the Capture and Admin areas, team pages with logo galleries (F-6), the season and
quarter reports, most dramatic match, rivalry of the month, and team head to head. The role of the token decides what a person may see; the API enforces it.

## Boards

`#/boards` shows three boards styled like the old desktop screens: the night summary, this night against the previous one (green = better, red = worse; losses, own goals and roscas count lower as better) and the all-time table. **Download PNG** saves the board as an image to paste in the chat; `#/boards?board=compare` (or `alltime`, `awards`) opens a board directly. Bots are left out. A fourth board, **Night awards**, shows the best player, his best partner and the third who shone, the worst player, who was dragged by him and the third who did nothing (rules: BR-SESSION-4). Sofi, Rodri, Fabri and Rafa are not regular players and are left off every board (`NOT_REGULAR` in `Boards.tsx`).

## Docker

`docker compose --profile web up -d --build web` builds the app (Node) and serves it with nginx on `WEB_PORT` (default 8081); nginx proxies `/api` to the backend. The token is still pasted in the page and sent by the browser; nginx does not inject one.
