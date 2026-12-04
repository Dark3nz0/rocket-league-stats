package com.thursdayrl.stats;

public record PlayerLeaderboardDto(
        long playerId, String name,
        long matchesPlayed, long wins, long losses, double winRate,
        long goals, long assists, long saves, long ownGoals,
        long mvp, long roscas,
        double avgGoals, double avgMvp, double avgRoscas,
        long championships, long longestWinStreak, long longestLossStreak) {}
