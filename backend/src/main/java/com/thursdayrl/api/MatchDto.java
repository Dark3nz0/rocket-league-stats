package com.thursdayrl.api;

import com.thursdayrl.domain.Match;
import com.thursdayrl.domain.Side;
import java.time.LocalDate;
import java.util.List;

public record MatchDto(Long id, LocalDate playedOn, String mode, String blueTeam, String orangeTeam,
                       int blueScore, int orangeScore, Side winner, boolean championship, String notes,
                       String imageUrl, String ingestionSource, List<PlayerStatDto> players) {

    public record PlayerStatDto(Long playerId, String name, Side side, int points, int goals, int assists,
                                int saves, int shots, int ownGoals, boolean rosca, boolean mvp) {}

    public static MatchDto from(Match m) {
        return new MatchDto(m.getId(), m.getPlayedOn(), m.getGameMode().getCode(),
                m.getBlueTeam() == null ? null : m.getBlueTeam().getName(),
                m.getOrangeTeam() == null ? null : m.getOrangeTeam().getName(),
                m.getBlueScore(), m.getOrangeScore(), m.winner(), m.isChampionship(), m.getNotes(),
                m.getImageUrl(), m.getIngestionSource(),
                m.getStats().stream().map(s -> new PlayerStatDto(s.getPlayer().getId(), s.getPlayer().getName(),
                        s.getSide(), s.getPoints(), s.getGoals(), s.getAssists(), s.getSaves(), s.getShots(),
                        s.getOwnGoals(), s.isRosca(), s.isMvp())).toList());
    }
}
