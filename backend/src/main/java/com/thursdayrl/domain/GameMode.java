package com.thursdayrl.domain;

import jakarta.persistence.*;

@Entity
@Table(name = "game_modes")
public class GameMode {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Short id;
    @Column(nullable = false, unique = true)
    private String code;

    protected GameMode() {}
    public GameMode(String code) { this.code = code; }

    public Short getId() { return id; }
    public String getCode() { return code; }
}
