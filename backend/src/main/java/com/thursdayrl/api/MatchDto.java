package com.thursdayrl.api;

import com.thursdayrl.champions.ChampionshipService.CrownResult;
import com.thursdayrl.domain.Match;
import com.thursdayrl.domain.Side;
import java.time.LocalDate;
import java.util.List;

public record MatchDto(Long id, LocalDate playedOn, String mode, String blueTeam, String orangeTeam,
                       int blueScore, int orangeScore, String winner, Side roscaSide, Side mazapanSide,
                       Boolean blueLed, Boolean orangeLed, Boolean wentOvertime,
                       boolean finalMatch, String notes, Long imageAssetId, String imageUrl,
                       String ingestionSource, CrownResult crowning, List<PlayerStatDto> players) {

    public record PlayerStatDto(Long playerId, String name, Side side, int points, int goals, int assists,
                                int saves, int shots, int ownGoals, boolean mvp, boolean bot) {}

    public static MatchDto from(Match m, String imageUrl, CrownResult crowning) {
        return new MatchDto(m.getId(), m.getPlayedOn(), m.getGameMode().getCode(),
                m.getBlueTeamName(), m.getOrangeTeamName(),
                m.getBlueScore(), m.getOrangeScore(), m.winner() == null ? "DRAW" : m.winner().name(), m.roscaSide(), m.mazapanSide(),
                m.getBlueLed(), m.getOrangeLed(), m.getWentOvertime(),
                m.isFinalMatch(), m.getNotes(), m.getImageAssetId(), imageUrl, m.getIngestionSource(), crowning,
                m.getStats().stream().map(s -> new PlayerStatDto(s.getPlayer().getId(), s.getPlayer().getName(),
                        s.getSide(), s.getPoints(), s.getGoals(), s.getAssists(), s.getSaves(), s.getShots(),
                        s.getOwnGoals(), s.isMvp(), s.getPlayer().isBot())).toList());
    }
}
