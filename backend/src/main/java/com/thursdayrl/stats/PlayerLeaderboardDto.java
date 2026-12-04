package com.thursdayrl.stats;

public record PlayerLeaderboardDto(
        long playerId, String name,
        long matchesPlayed, long wins, long losses, long draws, double winRate,
        long goals, long assists, long saves, long ownGoals,
        long mvp, long roscas, long superRoscas, long mazapans, long comebackWins,
        double avgGoals, double avgMvp, double avgRoscas,
        long championships, long longestWinStreak, long longestLossStreak,
        long longestChampionshipWinStreak, long longestChampionshipLossStreak) {}
