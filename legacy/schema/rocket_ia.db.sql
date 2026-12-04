BEGIN TRANSACTION;
CREATE TABLE IF NOT EXISTS "championships" (
	"id"	INTEGER,
	"date"	TEXT NOT NULL,
	"team_name"	TEXT NOT NULL,
	"j1"	TEXT,
	"j2"	TEXT,
	"j3"	TEXT,
	"j4"	TEXT,
	PRIMARY KEY("id" AUTOINCREMENT)
);
CREATE TABLE IF NOT EXISTS "historical_players_2026" (
	"name"	TEXT,
	"matches_played"	INTEGER,
	"wins"	INTEGER,
	"losses"	INTEGER,
	"goals"	INTEGER,
	"assists"	INTEGER,
	"saves"	INTEGER,
	"own_goals"	INTEGER,
	"mvp"	INTEGER,
	"roscas"	INTEGER,
	"win_rate"	REAL,
	"avg_roscas"	REAL,
	"avg_mvp"	REAL,
	"avg_goals"	REAL,
	"championships"	INTEGER,
	"winning_streak"	INTEGER,
	"losing_streak"	INTEGER,
	PRIMARY KEY("name")
);
CREATE TABLE IF NOT EXISTS "historical_players_alltime" (
	"name"	TEXT,
	"matches_played"	INTEGER,
	"wins"	INTEGER,
	"losses"	INTEGER,
	"goals"	INTEGER,
	"mvp"	INTEGER,
	"roscas"	INTEGER,
	"win_rate"	REAL,
	"avg_roscas"	REAL,
	"avg_mvp"	REAL,
	"avg_goals"	REAL,
	"championships"	INTEGER,
	"winning_streak"	INTEGER,
	"losing_streak"	INTEGER,
	PRIMARY KEY("name")
);
CREATE TABLE IF NOT EXISTS "historical_teams_2026" (
	"id"	INTEGER,
	"name"	TEXT NOT NULL,
	"matches_played"	INTEGER,
	"wins"	INTEGER,
	"losses"	INTEGER,
	"goals"	INTEGER,
	"roscas"	INTEGER,
	"win_rate"	REAL,
	"championships"	INTEGER,
	"members_count"	INTEGER,
	PRIMARY KEY("id")
);
CREATE TABLE IF NOT EXISTS "historical_teams_alltime" (
	"id"	INTEGER,
	"name"	TEXT NOT NULL,
	"matches_played"	INTEGER,
	"wins"	INTEGER,
	"losses"	INTEGER,
	"goals"	INTEGER,
	"roscas"	INTEGER,
	"win_rate"	REAL,
	"championships"	INTEGER,
	"members_count"	INTEGER,
	PRIMARY KEY("id")
);
CREATE TABLE IF NOT EXISTS "matches" (
	"id"	INTEGER,
	"date"	TEXT NOT NULL,
	"mode"	TEXT,
	"outcome"	TEXT,
	"teamBlueName"	TEXT,
	"teamOrangeName"	TEXT,
	"blueScore"	INTEGER,
	"orangeScore"	INTEGER,
	"myStats"	TEXT,
	"notes"	TEXT,
	"players"	TEXT,
	"imageUrl"	TEXT,
	"isChampionship"	INTEGER DEFAULT 0,
	PRIMARY KEY("id")
);
CREATE TABLE IF NOT EXISTS "pending_matches" (
	"id"	INTEGER,
	"date"	TEXT NOT NULL,
	"imageUrl"	TEXT NOT NULL,
	"notes"	TEXT,
	PRIMARY KEY("id" AUTOINCREMENT)
);
CREATE INDEX IF NOT EXISTS "idx_matches_date" ON "matches" (
	"date"
);
CREATE INDEX IF NOT EXISTS "idx_matches_teams" ON "matches" (
	"teamBlueName",
	"teamOrangeName"
);
COMMIT;
