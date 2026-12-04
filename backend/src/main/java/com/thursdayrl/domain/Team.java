package com.thursdayrl.domain;

import jakarta.persistence.*;

/** Identity only. Names live in team_names (history), logos in team_logos. */
@Entity
@Table(name = "teams")
public class Team {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    public Team() {}

    public Long getId() { return id; }
}
