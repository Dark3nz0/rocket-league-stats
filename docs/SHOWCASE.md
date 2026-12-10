# What the system tracks, and what you can show with it

A short tour of what the system tracks and which dashboards the data supports, written for the team (engineers, but kept light). How it works inside: [SYSTEM-OVERVIEW.md](SYSTEM-OVERVIEW.md). Design decisions: [REVIEW.md](REVIEW.md). Plan: [TASKS.md](TASKS.md).
Items marked **(needs input)** work only if that extra information is captured when the match is entered.

## 1. What gets recorded

**Every match**
- Date of the session and, when known, the exact time
- Game mode (3v3, 2v2, ...), blue team vs orange team, final score
- Whether it was **la final final** of the session
- Notes, and the end-of-match screenshot
- Whether the match went to overtime **(needs input)**
- Whether each team was ever ahead **(entered by hand)**: this is what makes "mazapan" possible. It is never guessed from the score
- Where it came from: typed by hand, screenshot, or (later) an automatic source

**Every player in every match**
- Team side, the classic scoreboard (points/score, goals, assists, saves, shots), own goals (autogoals), MVP
- Bots are tracked too, each one on its own, and hidden from dashboards unless asked for. They are recognised by their fixed names. They do not count as part of a team: a team of two people plus any bot is the same team

**Players**
- Name, platform, active or retired
- Skill grades, a representative logo (with an alternate and older ones) and record claims

**Teams**
- Any number of **names over time**: each name has the dates it was used, so old matches still show the name the team had that night
- Any number of **logos over time**, of two main kinds: the team **Logo** and the **Scene** (scenario), each with an alternate (second) version. The system warns when a team is missing a Logo or a Scene
- Former names (with placeholder dates until the real ones are known) and teams that exist only on paper, with their declared members
- Roster of every match (who played for whom)

**Finals and championships**
- The winner of the final is crowned automatically: title, date, the players on that team and the final match
- If the winning team has no name yet, the system asks for one (and a logo and a scene) at that moment. It is only asked once
- Teams without a name still exist: any player combination that has played together is tracked and shown by its players ("Ana / Cy") until it is named

**Side tournaments**
- One-day fun tournaments (1v1, pairs, teams, free for all): name, formats, Challonge link, bracket type, who ran it, rules, what happened and one logo. They do not track stats, so they are not part of any ranking

**Images**
- Logos and screenshots are not inside the database. Each one is a link or a file kept in a folder today (or a Google Drive link), and can be moved to cloud storage later without touching the match data

**History of changes**
- Every edit to matches, stats, players, teams, names, logos and championships is logged: what it was before, what it is now, when, and who did it

## 2. The numbers the system works out by itself

Nobody types these in; they are calculated from the matches.

| Name | Meaning |
|---|---|
| Victories / Losses / Draws | From the final score |
| Win rate | Wins divided by matches played |
| Points (score), Goals, Assists, Saves, Shots | Totals and averages per match, per player and per team; shooting % (goals per shot) |
| Autogoals | Own goals |
| **Rosca** (donut) | A team finished with 0 goals; the team and every player on it get the rosca (one player at 0 goals on a team that scored is not a rosca) |
| **Super rosca** | Everyone on a team finished with 0 goals, assists, saves and shots (points do not count); the team and every player on it get it |
| **Mazapan** | The team that was winning at some point and ended up losing. Entered by hand, shown as "mazapan" in the UI |
| Comeback win | The opposite of mazapan: won after the rival had led **(needs input)** |
| MVP count | Times chosen MVP |
| Win and loss streaks | Longest run in a row, overall and in championships |
| Championships | Number won, per player and per team |
| **Finals reached / won / lost** | Counted only on final matches, per team and per player, optionally by year |
| Final win rate | Finals won divided by finals reached |
| Championship streaks | Consecutive championship weeks won, or lost |

## 3. Time views

Everything above can be sliced by **week**, **quarter**, **year**, **all-time** or any custom date range, for **each player** and for **each team**.
Weeks, quarters and years also come with the **difference against the previous period**: "this week +2 wins, -1 rosca versus last week".

## 4. Dashboards that come almost for free

**Thursday night recap**
- Results of the night, MVP, rosca and super rosca of the night, mazapans, who improved or dropped versus last week

**Leaderboard**
- Ranking by wins, win rate, goals, saves, MVPs with a filter for all-time, year, quarter or dates
- Hall of shame: most roscas, most super roscas, most autogoals, most mazapans suffered
- Hall of fame: longest win streak, most comeback wins, most championships

**Player profile**
- Trend line of wins, goals and saves by week or quarter
- Streak tracker (current and best), championships won
- Who they win most with, and who they struggle against

**Team page**
- Name history and logo gallery (Logo and Scene side by side, by date)
- Results, goals for and against, rosca record, mazapan record
- Championship trophy shelf

**Season and quarter reports**
- Best team, best player, biggest improvement, biggest collapse
- Quarter-by-quarter and year-by-year comparison

**Finals board**
- Finals reached vs won per team (named or not), final win rate, who has the most finals without a title
- "Pending crowning": champions still waiting for a name, logo or scene

**Championship board**
- Weekly champion timeline, longest reigns, players on a losing streak in championships

**Match review**
- Feed of matches with screenshot, notes and the key moments (overtime, mazapan, rosca)

**Data health (for maintainers)**
- Teams missing a Logo or Scene, matches missing the "was ahead" information, images that could not be found, history of recent edits

### Skills, player logos and the record wall
- **Skill radar** per player: nine skills graded 0 to 5 (Fundamentos, Precisión, Vuelo, Demolición, Defensa, Definición, Cazagoleo, Vendepatriotismo, Asistencias), with the history so you can see who improved.
- **Player card**: representative logo (it can change), skills, totals, titles.
- **Record wall**: the 26 named records (As, Rompe Redes, Presumido, Traidor, Just Win Baby, Voodoo People, Champion...). Seventeen are computed and show who holds them today next to the old sheet value (Cruz Azul and Tournament Champion count side-tournament podiums entered by hand, so they stay empty until then); eight (Bumper, Kill them all, Estas ahi?, Que siga la fiesta, Venado, Lentiña, Precoz, The Shadow) cannot be computed because the data is not captured yet, so they are kept by hand.

## 5. Later (not planned yet)
- Full replay-file statistics (possession, idle time, air goals, boost...) as a late version; the design leaves room for it

## 6. Ideas that the same data supports later
- Head-to-head records between two players or two teams
- "Rivalry of the month" and "most dramatic match" (overtime, mazapan, biggest swing)
- Fair-team suggestions for the next Thursday from past performance
- Share cards for the group chat: weekly winners, new records, "donut alert"
- Automatic capture from screenshots, then from replay tools, filling the same fields
