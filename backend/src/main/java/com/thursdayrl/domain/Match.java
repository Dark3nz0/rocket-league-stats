package com.thursdayrl.domain;

import jakarta.persistence.*;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.List;

@Entity
@Table(name = "matches")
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
    @Column(name = "is_championship", nullable = false)
    private boolean championship;
    private String notes;
    @Column(name = "image_url")
    private String imageUrl;
    @Column(name = "ingestion_source", nullable = false)
    private String ingestionSource = "MANUAL";
    @Column(name = "external_match_id", unique = true)
    private String externalMatchId;

    @OneToMany(mappedBy = "match", cascade = CascadeType.ALL, orphanRemoval = true)
    private List<MatchPlayerStat> stats = new ArrayList<>();

    protected Match() {}

    public Match(LocalDate playedOn, OffsetDateTime playedAt, GameMode gameMode, Team blueTeam, Team orangeTeam,
                 int blueScore, int orangeScore, boolean championship, String notes, String imageUrl,
                 String ingestionSource, String externalMatchId) {
        this.playedOn = playedOn; this.playedAt = playedAt; this.gameMode = gameMode;
        this.blueTeam = blueTeam; this.orangeTeam = orangeTeam;
        this.blueScore = blueScore; this.orangeScore = orangeScore; this.championship = championship;
        this.notes = notes; this.imageUrl = imageUrl;
        this.ingestionSource = ingestionSource; this.externalMatchId = externalMatchId;
    }

    public void addStat(MatchPlayerStat s) { stats.add(s); s.attachTo(this); }

    /** Derived, never stored. */
    public Side winner() {
        return blueScore > orangeScore ? Side.BLUE : (orangeScore > blueScore ? Side.ORANGE : null);
    }

    public Long getId() { return id; }
    public LocalDate getPlayedOn() { return playedOn; }
    public OffsetDateTime getPlayedAt() { return playedAt; }
    public GameMode getGameMode() { return gameMode; }
    public Team getBlueTeam() { return blueTeam; }
    public Team getOrangeTeam() { return orangeTeam; }
    public int getBlueScore() { return blueScore; }
    public int getOrangeScore() { return orangeScore; }
    public boolean isChampionship() { return championship; }
    public String getNotes() { return notes; }
    public String getImageUrl() { return imageUrl; }
    public String getIngestionSource() { return ingestionSource; }
    public String getExternalMatchId() { return externalMatchId; }
    public List<MatchPlayerStat> getStats() { return stats; }
}
