package com.thursdayrl.ingestion;

import com.thursdayrl.assets.AssetService;
import com.thursdayrl.domain.*;
import com.thursdayrl.repository.*;
import jakarta.persistence.EntityManager;
import java.time.LocalDate;
import java.util.Comparator;
import java.util.HashSet;
import java.util.Locale;
import java.util.Set;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class MatchIngestionService implements MatchIngestionPort {

    private final MatchRepository matches;
    private final PlayerRepository players;
    private final TeamRepository teams;
    private final GameModeRepository modes;
    private final TeamNameRepository teamNames;
    private final AssetService assets;
    private final EntityManager em;

    public MatchIngestionService(MatchRepository matches, PlayerRepository players,
                                 TeamRepository teams, GameModeRepository modes,
                                 TeamNameRepository teamNames, AssetService assets, EntityManager em) {
        this.em = em;
        this.matches = matches; this.players = players; this.teams = teams; this.modes = modes;
        this.teamNames = teamNames; this.assets = assets;
    }

    @Override
    @Transactional
    public Match ingest(IngestMatchCommand cmd) {
        if (cmd.externalMatchId() != null && matches.existsByExternalMatchId(cmd.externalMatchId())) {
            throw new DuplicateMatchException(cmd.externalMatchId());
        }
        Set<String> seen = new HashSet<>();
        for (var p : cmd.players()) {
            if (!seen.add(p.playerName().trim().toLowerCase(Locale.ROOT))) {
                throw new IllegalArgumentException("Player listed twice: " + p.playerName());
            }
        }
        String modeCode = cmd.mode() == null || cmd.mode().isBlank() ? "UNKNOWN" : cmd.mode().trim().toUpperCase(Locale.ROOT);
        GameMode mode = modes.findByCode(modeCode).orElseGet(() -> modes.save(new GameMode(modeCode)));

        Match match = new Match(cmd.playedOn(), cmd.playedAt(), mode,
                team(cmd.blueTeamName(), cmd.playedOn()), team(cmd.orangeTeamName(), cmd.playedOn()),
                cmd.blueScore(), cmd.orangeScore(), cmd.blueLed(), cmd.orangeLed(), cmd.wentOvertime(),
                cmd.championship(), cmd.notes(), imageAssetId(cmd),
                cmd.ingestionSource() == null ? "MANUAL" : cmd.ingestionSource(), cmd.externalMatchId());

        for (var p : cmd.players()) {
            match.addStat(new MatchPlayerStat(player(p.playerName()), p.side(), p.points(), p.goals(),
                    p.assists(), p.saves(), p.shots(), p.ownGoals(), p.mvp()));
        }
        Match saved = matches.saveAndFlush(match);
        em.refresh(saved);   // loads read-only derived fields (team names as of the match date)
        return saved;
    }

    private Player player(String name) {
        String clean = name.trim().replaceAll("\\s+", " ");
        return players.findByNameIgnoreCase(clean).orElseGet(() -> players.save(new Player(clean)));
    }

    private Long imageAssetId(IngestMatchCommand cmd) {
        if (cmd.imageAssetId() != null) return assets.get(cmd.imageAssetId()).getId();
        if (cmd.imageUrl() != null && !cmd.imageUrl().isBlank()) return assets.registerExternalUrl(cmd.imageUrl()).getId();
        return null;
    }

    /** Finds the team that carried this name on the match date (or most recently); creates a new team otherwise. */
    private Team team(String name, LocalDate on) {
        if (name == null || name.isBlank()) return null;
        String clean = name.trim().replaceAll("\\s+", " ");
        return teamNames.findByNameIgnoreCase(clean).stream()
                .max(Comparator.<TeamName, Boolean>comparing(n -> n.covers(on))
                        .thenComparing(n -> n.getValidFrom() == null ? LocalDate.MIN : n.getValidFrom()))
                .map(TeamName::getTeam)
                .orElseGet(() -> {
                    Team t = teams.save(new Team());
                    teamNames.save(new TeamName(t, clean));
                    return t;
                });
    }
}
