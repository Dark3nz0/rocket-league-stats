package com.thursdayrl.domain;

import jakarta.persistence.*;
import java.time.LocalDate;

@Entity
@Table(name = "team_names")
public class TeamName {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    @ManyToOne(fetch = FetchType.LAZY, optional = false) @JoinColumn(name = "team_id")
    private Team team;
    @Column(nullable = false)
    private String name;
    @Column(name = "valid_from") private LocalDate validFrom;
    @Column(name = "valid_to") private LocalDate validTo;

    protected TeamName() {}
    public TeamName(Team team, String name) { this.team = team; this.name = name; }

    public Team getTeam() { return team; }
    public String getName() { return name; }
    public LocalDate getValidFrom() { return validFrom; }
    public LocalDate getValidTo() { return validTo; }

    public boolean covers(LocalDate d) {
        return (validFrom == null || !validFrom.isAfter(d)) && (validTo == null || validTo.isAfter(d));
    }
}
