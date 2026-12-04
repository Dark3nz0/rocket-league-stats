package com.thursdayrl.domain;

import jakarta.persistence.*;

@Entity
@Table(name = "known_bot_names")
public class KnownBotName {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    @Column(nullable = false)
    private String name;

    protected KnownBotName() {}
    public KnownBotName(String name) { this.name = name; }

    public Long getId() { return id; }
    public String getName() { return name; }
}
