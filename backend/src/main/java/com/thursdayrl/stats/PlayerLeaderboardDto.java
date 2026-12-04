package com.thursdayrl.stats;

/** points = the in-game Score column. Averages are per match played. */
public record PlayerLeaderboardDto(
        long playerId, String name, boolean bot,
        long matchesPlayed, long wins, long losses, long draws, double winRate,
        long points, long goals, long assists, long saves, long shots, long ownGoals,
        double avgPoints, double avgGoals, double avgAssists, double avgSaves, double avgShots, double shootingPct,
        long mvp, long roscas, long superRoscas, long mazapans, long comebackWins,
        double avgMvp, double avgRoscas,
        long championships, long longestWinStreak, long longestLossStreak,
        long longestChampionshipWinStreak, long longestChampionshipLossStreak) {}
