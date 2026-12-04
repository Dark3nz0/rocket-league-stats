package com.thursdayrl.domain;

import jakarta.persistence.*;
import java.io.Serializable;
import java.util.Objects;

@Entity
@Table(name = "match_player_stats")
public class MatchPlayerStat {

    @Embeddable
    public static class Key implements Serializable {
        @Column(name = "match_id") private Long matchId;
        @Column(name = "player_id") private Long playerId;
        protected Key() {}
        public Key(Long matchId, Long playerId) { this.matchId = matchId; this.playerId = playerId; }
        @Override public boolean equals(Object o) {
            return o instanceof Key k && Objects.equals(matchId, k.matchId) && Objects.equals(playerId, k.playerId);
        }
        @Override public int hashCode() { return Objects.hash(matchId, playerId); }
    }

    @EmbeddedId
    private Key id = new Key();

    @ManyToOne(fetch = FetchType.LAZY) @MapsId("matchId") @JoinColumn(name = "match_id")
    private Match match;
    @ManyToOne(fetch = FetchType.LAZY, optional = false) @MapsId("playerId") @JoinColumn(name = "player_id")
    private Player player;

    @Enumerated(EnumType.STRING) @Column(nullable = false)
    private Side side;
    private int points, goals, assists, saves, shots;
    @Column(name = "own_goals") private int ownGoals;
    private boolean rosca, mvp;

    protected MatchPlayerStat() {}

    public MatchPlayerStat(Player player, Side side, int points, int goals, int assists, int saves, int shots,
                           int ownGoals, boolean rosca, boolean mvp) {
        this.player = player; this.side = side; this.points = points; this.goals = goals;
        this.assists = assists; this.saves = saves; this.shots = shots; this.ownGoals = ownGoals;
        this.rosca = rosca; this.mvp = mvp;
    }

    void attachTo(Match m) { this.match = m; }

    public Player getPlayer() { return player; }
    public Side getSide() { return side; }
    public int getPoints() { return points; }
    public int getGoals() { return goals; }
    public int getAssists() { return assists; }
    public int getSaves() { return saves; }
    public int getShots() { return shots; }
    public int getOwnGoals() { return ownGoals; }
    public boolean isRosca() { return rosca; }
    public boolean isMvp() { return mvp; }
}
