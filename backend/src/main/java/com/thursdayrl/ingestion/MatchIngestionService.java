package com.thursdayrl.ingestion;

import com.thursdayrl.domain.*;
import com.thursdayrl.repository.*;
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

    public MatchIngestionService(MatchRepository matches, PlayerRepository players,
                                 TeamRepository teams, GameModeRepository modes) {
        this.matches = matches; this.players = players; this.teams = teams; this.modes = modes;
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
                team(cmd.blueTeamName()), team(cmd.orangeTeamName()),
                cmd.blueScore(), cmd.orangeScore(), cmd.championship(), cmd.notes(), cmd.imageUrl(),
                cmd.ingestionSource() == null ? "MANUAL" : cmd.ingestionSource(), cmd.externalMatchId());

        for (var p : cmd.players()) {
            boolean rosca = p.roscaOverride() != null ? p.roscaOverride() : p.points() == 0;
            match.addStat(new MatchPlayerStat(player(p.playerName()), p.side(), p.points(), p.goals(),
                    p.assists(), p.saves(), p.shots(), p.ownGoals(), rosca, p.mvp()));
        }
        return matches.save(match);
    }

    private Player player(String name) {
        String clean = name.trim().replaceAll("\\s+", " ");
        return players.findByNameIgnoreCase(clean).orElseGet(() -> players.save(new Player(clean)));
    }

    private Team team(String name) {
        if (name == null || name.isBlank()) return null;
        String clean = name.trim().replaceAll("\\s+", " ");
        return teams.findByNameIgnoreCase(clean).orElseGet(() -> teams.save(new Team(clean)));
    }
}
