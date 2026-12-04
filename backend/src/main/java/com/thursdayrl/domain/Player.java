package com.thursdayrl.domain;

import jakarta.persistence.*;

@Entity
@Table(name = "players")
public class Player {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    @Column(nullable = false)
    private String name;
    private String platform;
    @Column(name = "external_platform_id")
    private String externalPlatformId;
    @Column(name = "is_active", nullable = false)
    private boolean active = true;
    /** AI bot: tracked on its own, never part of a team */
    @Column(name = "is_bot", nullable = false)
    private boolean bot;

    protected Player() {}
    public Player(String name) { this.name = name; }
    public Player(String name, boolean bot) { this.name = name; this.bot = bot; }

    public Long getId() { return id; }
    public String getName() { return name; }
    public String getPlatform() { return platform; }
    public String getExternalPlatformId() { return externalPlatformId; }
    public boolean isActive() { return active; }
    public boolean isBot() { return bot; }
}
