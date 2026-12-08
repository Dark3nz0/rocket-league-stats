package com.thursdayrl.domain;

import jakarta.persistence.*;
import org.hibernate.annotations.Formula;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.List;

@Entity
@Table(name = "matches")
@org.hibernate.annotations.SQLRestriction("deleted_at IS NULL")
public class Match {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    @Column(name = "played_on", nullable = false)
    private LocalDate playedOn;
    @Column(name = "played_at")
    private OffsetDateTime playedAt;
    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "game_mode_id")
    private GameMode gameMode;
    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "blue_team_id")
    private Team blueTeam;
    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "orange_team_id")
    private Team orangeTeam;
    @Column(name = "blue_score", nullable = false)
    private int blueScore;
    @Column(name = "orange_score", nullable = false)
    private int orangeScore;
    /** "la final final": last match of the session; its winner is crowned */
    @Column(name = "is_final", nullable = false)
    private boolean finalMatch;
    @Column(name = "blue_led") private Boolean blueLed;
    @Column(name = "orange_led") private Boolean orangeLed;
    @Column(name = "went_overtime") private Boolean wentOvertime;
    private String notes;
    @Column(name = "image_asset_id")
    private Long imageAssetId;

    /** read-only: team name as it was on the match date */
    @Formula("(SELECT r.blue_team_name FROM v_match_results r WHERE r.id = id)")
    private String blueTeamName;
    @Formula("(SELECT r.orange_team_name FROM v_match_results r WHERE r.id = id)")
    private String orangeTeamName;
    @Column(name = "ingestion_source", nullable = false)
    private String ingestionSource = "MANUAL";
    @Column(name = "external_match_id", unique = true)
    private String externalMatchId;

    @OneToMany(mappedBy = "match", cascade = CascadeType.ALL, orphanRemoval = true)
    private List<MatchPlayerStat> stats = new ArrayList<>();

    protected Match() {}

    public Match(LocalDate playedOn, OffsetDateTime playedAt, GameMode gameMode, Team blueTeam, Team orangeTeam,
                 int blueScore, int orangeScore, Boolean blueLed, Boolean orangeLed, Boolean wentOvertime,
                 boolean finalMatch, String notes, Long imageAssetId,
                 String ingestionSource, String externalMatchId) {
        this.playedOn = playedOn; this.playedAt = playedAt; this.gameMode = gameMode;
        this.blueTeam = blueTeam; this.orangeTeam = orangeTeam;
        this.blueScore = blueScore; this.orangeScore = orangeScore; this.finalMatch = finalMatch;
        this.blueLed = blueLed; this.orangeLed = orangeLed; this.wentOvertime = wentOvertime;
        this.notes = notes; this.imageAssetId = imageAssetId;
        this.ingestionSource = ingestionSource; this.externalMatchId = externalMatchId;
    }

    /** Replaces every editable field (fixing a typo); the stats are replaced separately. */
    public void replaceWith(LocalDate playedOn, OffsetDateTime playedAt, GameMode gameMode, Team blue, Team orange,
                            int blueScore, int orangeScore, Boolean blueLed, Boolean orangeLed, Boolean wentOvertime,
                            boolean finalMatch, String notes, Long imageAssetId, String externalMatchId) {
        this.playedOn = playedOn; this.playedAt = playedAt; this.gameMode = gameMode;
        this.blueTeam = blue; this.orangeTeam = orange; this.blueScore = blueScore; this.orangeScore = orangeScore;
        this.blueLed = blueLed; this.orangeLed = orangeLed; this.wentOvertime = wentOvertime;
        this.finalMatch = finalMatch; this.notes = notes; this.imageAssetId = imageAssetId;
        this.externalMatchId = externalMatchId;
    }

    public void addStat(MatchPlayerStat s) { stats.add(s); s.attachTo(this); }

    /** Derived, never stored. */
    public Side winner() {
        return blueScore > orangeScore ? Side.BLUE : (orangeScore > blueScore ? Side.ORANGE : null);
    }

    /** Side that finished with 0 goals while the other scored (donut), else null. */
    public Side roscaSide() {
        if (blueScore == 0 && orangeScore > 0) return Side.BLUE;
        if (orangeScore == 0 && blueScore > 0) return Side.ORANGE;
        return null;
    }

    /** Side that led at some point and still lost, else null (needs the *_led flags). */
    public Side mazapanSide() {
        if (blueScore > orangeScore && Boolean.TRUE.equals(orangeLed)) return Side.ORANGE;
        if (orangeScore > blueScore && Boolean.TRUE.equals(blueLed)) return Side.BLUE;
        return null;
    }

    public Long getId() { return id; }
    public LocalDate getPlayedOn() { return playedOn; }
    public OffsetDateTime getPlayedAt() { return playedAt; }
    public GameMode getGameMode() { return gameMode; }
    public Team getBlueTeam() { return blueTeam; }
    public Team getOrangeTeam() { return orangeTeam; }
    public int getBlueScore() { return blueScore; }
    public int getOrangeScore() { return orangeScore; }
    public boolean isFinalMatch() { return finalMatch; }
    public String getNotes() { return notes; }
    public Long getImageAssetId() { return imageAssetId; }
    public Boolean getBlueLed() { return blueLed; }
    public Boolean getOrangeLed() { return orangeLed; }
    public Boolean getWentOvertime() { return wentOvertime; }
    public String getBlueTeamName() { return blueTeamName; }
    public String getOrangeTeamName() { return orangeTeamName; }
    public String getIngestionSource() { return ingestionSource; }
    public String getExternalMatchId() { return externalMatchId; }
    public List<MatchPlayerStat> getStats() { return stats; }
}
