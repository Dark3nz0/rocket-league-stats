package com.thursdayrl.ingestion;

import com.thursdayrl.assets.AssetService;
import com.thursdayrl.champions.ChampionshipService;
import com.thursdayrl.champions.ChampionshipService.CrownResult;
import com.thursdayrl.domain.*;
import com.thursdayrl.repository.*;
import jakarta.persistence.EntityManager;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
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
    private final ChampionshipService championships;
    private final NamedParameterJdbcTemplate jdbc;
    private final EntityManager em;
    private final KnownBotNameRepository knownBots;
    private final com.thursdayrl.audit.AuditLog audit;

    public MatchIngestionService(MatchRepository matches, PlayerRepository players, TeamRepository teams,
                                 GameModeRepository modes, TeamNameRepository teamNames, AssetService assets,
                                 ChampionshipService championships, NamedParameterJdbcTemplate jdbc, EntityManager em,
                                 KnownBotNameRepository knownBots, com.thursdayrl.audit.AuditLog audit) {
        this.knownBots = knownBots; this.audit = audit;
        this.matches = matches; this.players = players; this.teams = teams; this.modes = modes;
        this.teamNames = teamNames; this.assets = assets; this.championships = championships;
        this.jdbc = jdbc; this.em = em;
    }

    @Override
    @Transactional
    public IngestResult ingest(IngestMatchCommand cmd) {
        if (cmd.externalMatchId() != null && matches.existsByExternalMatchId(cmd.externalMatchId())) {
            throw new DuplicateMatchException(cmd.externalMatchId());
        }
        validate(cmd);

        String modeCode = cmd.mode() == null || cmd.mode().isBlank() ? "UNKNOWN" : cmd.mode().trim().toUpperCase(Locale.ROOT);
        GameMode mode = modes.findByCode(modeCode).orElseGet(() -> modes.save(new GameMode(modeCode)));

        // resolve players first: teams without a name are identified by who played
        Map<IngestMatchCommand.PlayerStatInput, Player> resolved = new LinkedHashMap<>();
        Map<Side, List<Long>> rosters = new java.util.EnumMap<>(Side.class);
        for (var p : cmd.players()) {
            Player player = player(p.playerName(), p.bot());
            resolved.put(p, player);
            if (!player.isBot()) {   // bots are not team members: {A, B, botX} is the same team as {A, B, botY}
                rosters.computeIfAbsent(p.side(), k -> new ArrayList<>()).add(player.getId());
            }
        }
        checkResolved(resolved);
        Team blue = team(cmd.blueTeamName(), cmd.playedOn(), rosters.get(Side.BLUE));
        Team orange = team(cmd.orangeTeamName(), cmd.playedOn(), rosters.get(Side.ORANGE));

        Match match = new Match(cmd.playedOn(), cmd.playedAt(), mode, blue, orange,
                cmd.blueScore(), cmd.orangeScore(), cmd.blueLed(), cmd.orangeLed(), cmd.wentOvertime(),
                cmd.finalMatch(), cmd.notes(), imageAssetId(cmd),
                cmd.ingestionSource() == null ? "MANUAL" : cmd.ingestionSource(), cmd.externalMatchId());
        resolved.forEach((p, player) -> match.addStat(new MatchPlayerStat(player, p.side(), p.points(), p.goals(),
                p.assists(), p.saves(), p.shots(), p.ownGoals(), p.mvp())));

        Match saved = matches.saveAndFlush(match);
        em.refresh(saved);   // loads read-only derived fields (team label as of the match date)

        CrownResult crowning = null;
        if (saved.isFinalMatch()) {
            Side winner = saved.winner();
            Team champion = winner == Side.BLUE ? blue : orange;
            crowning = championships.crown(saved.getId(), champion.getId(), saved.getPlayedOn(),
                    rosters.get(winner), cmd.crowning());
            em.refresh(saved);   // the crowning may just have named the team
        }
        return new IngestResult(saved, crowning);
    }

    @Override
    @Transactional
    public IngestResult replace(long matchId, IngestMatchCommand cmd) {
        Match match = matches.findById(matchId).orElseThrow(() -> notFound(matchId));
        if (cmd.externalMatchId() != null && matches.findByExternalMatchId(cmd.externalMatchId())
                .filter(o -> !o.getId().equals(matchId)).isPresent()) {
            throw new DuplicateMatchException(cmd.externalMatchId());
        }
        validate(cmd, matchId);
        championships.uncrown(matchId);
        match.getStats().clear();
        em.flush();   // delete the old stat rows before inserting new ones that may share a key

        String modeCode = cmd.mode() == null || cmd.mode().isBlank() ? "UNKNOWN" : cmd.mode().trim().toUpperCase(Locale.ROOT);
        GameMode mode = modes.findByCode(modeCode).orElseGet(() -> modes.save(new GameMode(modeCode)));
        Map<IngestMatchCommand.PlayerStatInput, Player> resolved = new LinkedHashMap<>();
        Map<Side, List<Long>> rosters = new java.util.EnumMap<>(Side.class);
        for (var p : cmd.players()) {
            Player player = player(p.playerName(), p.bot());
            resolved.put(p, player);
            if (!player.isBot()) rosters.computeIfAbsent(p.side(), k -> new ArrayList<>()).add(player.getId());
        }
        checkResolved(resolved);
        Team blue = team(cmd.blueTeamName(), cmd.playedOn(), rosters.get(Side.BLUE));
        Team orange = team(cmd.orangeTeamName(), cmd.playedOn(), rosters.get(Side.ORANGE));
        match.replaceWith(cmd.playedOn(), cmd.playedAt(), mode, blue, orange, cmd.blueScore(), cmd.orangeScore(),
                cmd.blueLed(), cmd.orangeLed(), cmd.wentOvertime(), cmd.finalMatch(), cmd.notes(), imageAssetId(cmd),
                cmd.externalMatchId());
        resolved.forEach((p, player) -> match.addStat(new MatchPlayerStat(player, p.side(), p.points(), p.goals(),
                p.assists(), p.saves(), p.shots(), p.ownGoals(), p.mvp())));
        Match saved = matches.saveAndFlush(match);
        em.refresh(saved);

        CrownResult crowning = null;
        if (saved.isFinalMatch()) {
            Side winner = saved.winner();
            crowning = championships.crown(saved.getId(), (winner == Side.BLUE ? blue : orange).getId(),
                    saved.getPlayedOn(), rosters.get(winner), cmd.crowning());
            em.refresh(saved);
        }
        return new IngestResult(saved, crowning);
    }

    @Override
    @Transactional
    public void delete(long matchId) {
        matches.findById(matchId).orElseThrow(() -> notFound(matchId));
        championships.uncrown(matchId);
        audit.track("matches", List.of("id"), "id = :id", Map.of("id", matchId), () ->
                jdbc.update("UPDATE matches SET deleted_at = NOW() WHERE id = :id", Map.of("id", matchId)));
        em.clear();
    }

    @Override
    @Transactional
    public IngestResult restore(long matchId) {
        Map<String, Object> row;
        try {
            row = jdbc.queryForMap("SELECT is_final, played_on FROM matches WHERE id = :id AND deleted_at IS NOT NULL",
                    Map.of("id", matchId));
        } catch (org.springframework.dao.EmptyResultDataAccessException e) {
            throw new org.springframework.web.server.ResponseStatusException(
                    org.springframework.http.HttpStatus.NOT_FOUND, "no deleted match " + matchId);
        }
        boolean isFinal = Boolean.TRUE.equals(row.get("is_final"));
        Integer idTaken = jdbc.queryForObject("""
                SELECT COUNT(*) FROM matches d JOIN matches a ON a.external_match_id = d.external_match_id
                 AND a.deleted_at IS NULL AND a.id <> d.id WHERE d.id = :id""", Map.of("id", matchId), Integer.class);
        if (idTaken != null && idTaken > 0) {
            throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.CONFLICT,
                    "Cannot restore: another active match already uses this match's external id; delete it first");
        }
        if (isFinal) {
            Integer sameDay = jdbc.queryForObject(
                    "SELECT COUNT(*) FROM matches WHERE is_final AND played_on = :d AND deleted_at IS NULL",
                    Map.of("d", row.get("played_on")), Integer.class);
            if (sameDay != null && sameDay > 0) {
                throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.CONFLICT,
                        "There is already a final on that date; delete it first");
            }
        }
        audit.track("matches", List.of("id"), "id = :id", Map.of("id", matchId), () ->
                jdbc.update("UPDATE matches SET deleted_at = NULL WHERE id = :id", Map.of("id", matchId)));
        em.clear();
        Match match = matches.findById(matchId).orElseThrow(() -> notFound(matchId));
        CrownResult crowning = null;
        if (match.isFinalMatch() && match.winner() != null) {
            Side winner = match.winner();
            List<Long> winners = match.getStats().stream().filter(st -> st.getSide() == winner)
                    .map(MatchPlayerStat::getPlayer).filter(pl -> !pl.isBot()).map(Player::getId).toList();
            Team champion = winner == Side.BLUE ? match.getBlueTeam() : match.getOrangeTeam();
            crowning = championships.crown(matchId, champion.getId(), match.getPlayedOn(), winners, null);
            em.refresh(match);
        }
        return new IngestResult(match, crowning);
    }

    private static org.springframework.web.server.ResponseStatusException notFound(long id) {
        return new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.NOT_FOUND, "match " + id);
    }

    /** Names and aliases can point at one player: a human cannot be listed twice or on both sides, whatever the spelling. */
    private static void checkResolved(Map<IngestMatchCommand.PlayerStatInput, Player> resolved) {
        Set<String> seen = new HashSet<>();
        resolved.forEach((p, player) -> {
            if (!seen.add(player.getId() + "|" + p.side())) throw new IllegalArgumentException("Player listed twice: " + p.playerName());
            if (!player.isBot() && seen.contains(player.getId() + "|" + (p.side() == Side.BLUE ? Side.ORANGE : Side.BLUE))) {
                throw new IllegalArgumentException("Player listed on both sides: " + p.playerName());
            }
        });
    }

    private void validate(IngestMatchCommand cmd) { validate(cmd, null); }

    private void validate(IngestMatchCommand cmd, Long selfId) {
        Set<String> seen = new HashSet<>();
        for (var p : cmd.players()) {
            String name = p.playerName().trim().toLowerCase(Locale.ROOT);
            if (!seen.add(name + "|" + p.side())) {
                throw new IllegalArgumentException("Player listed twice: " + p.playerName());
            }
            // only a bot can play for both sides of one match
            boolean otherSide = seen.contains(name + "|" + (p.side() == Side.BLUE ? Side.ORANGE : Side.BLUE));
            if (otherSide && !p.bot() && !knownBots.existsByNameIgnoreCase(p.playerName().trim())) {
                throw new IllegalArgumentException("Player listed on both sides: " + p.playerName());
            }
        }
        boolean blueWon = cmd.blueScore() > cmd.orangeScore(), orangeWon = cmd.orangeScore() > cmd.blueScore();
        // "was ahead at some point" is entered by hand; the winner was ahead at the end, so it cannot be false
        if ((blueWon && Boolean.FALSE.equals(cmd.blueLed())) || (orangeWon && Boolean.FALSE.equals(cmd.orangeLed()))) {
            throw new IllegalArgumentException("The winning team must have led at some point (blueLed/orangeLed)");
        }
        if (cmd.finalMatch()) {
            if (!blueWon && !orangeWon) throw new IllegalArgumentException("A final cannot end in a draw");
            Side winner = blueWon ? Side.BLUE : Side.ORANGE;
            if (cmd.players().stream().noneMatch(p -> p.side() == winner && !p.bot())) {
                throw new IllegalArgumentException("A final needs human players on the winning side");
            }
            Integer sameDay = jdbc.queryForObject("SELECT COUNT(*) FROM matches WHERE is_final AND played_on = :d AND deleted_at IS NULL AND id <> :self",
                    java.util.Map.of("d", cmd.playedOn(), "self", selfId == null ? -1L : selfId), Integer.class);
            if (sameDay != null && sameDay > 0) {
                throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.CONFLICT,
                        "There is already a final on " + cmd.playedOn() + " (one final per session)");
            }
        }
    }

    private Long imageAssetId(IngestMatchCommand cmd) {
        if (cmd.imageAssetId() != null) return assets.get(cmd.imageAssetId()).getId();
        if (cmd.imageUrl() != null && !cmd.imageUrl().isBlank()) return assets.registerExternalUrl(cmd.imageUrl()).getId();
        return null;
    }

    /** Player whose alias is this name (a typo, nickname or merged duplicate), or null. */
    private Player aliasOwner(String name) {
        var ids = jdbc.queryForList("SELECT player_id FROM player_aliases WHERE lower(alias) = lower(:n)",
                Map.of("n", name), Long.class);
        return ids.isEmpty() ? null : players.findById(ids.get(0)).orElse(null);
    }

    /** The stored flag wins for known players; claiming a human is a bot (or the reverse name clash) is rejected. */
    private Player player(String name, boolean bot) {
        String clean = name.trim().replaceAll("\\s+", " ");
        Player found = players.findByNameIgnoreCase(clean).orElseGet(() -> aliasOwner(clean));
        if (found == null) return players.save(new Player(clean, bot || knownBots.existsByNameIgnoreCase(clean)));
        if (bot && !found.isBot()) {
            throw new IllegalArgumentException("'" + clean + "' is a human player, not a bot");
        }
        return found;
    }

    /**
     * Team for one side of the match.
     * - name given and known on that date  -> that team
     * - name given, unknown, but this exact roster already played as an unnamed team -> that team gets the name
     * - name given, unknown -> new named team
     * - no name -> the team that already fielded exactly this roster, else a new unnamed team
     * - no players and no name -> null
     */
    private Team team(String name, LocalDate on, List<Long> roster) {
        boolean named = name != null && !name.isBlank();
        if (named) {
            String clean = name.trim().replaceAll("\\s+", " ");
            var known = teamNames.findByNameIgnoreCase(clean).stream()
                    .max(Comparator.<TeamName, Boolean>comparing(n -> n.covers(on))
                            .thenComparing(n -> n.getValidFrom() == null ? LocalDate.MIN : n.getValidFrom()))
                    .map(TeamName::getTeam);
            if (known.isPresent()) return known.get();
            Team team = rosterTeamWithoutName(roster).orElseGet(() -> teams.save(new Team()));
            teamNames.save(new TeamName(team, clean));
            return team;
        }
        if (roster == null || roster.isEmpty()) return null;
        return rosterTeam(roster).orElseGet(() -> teams.save(new Team()));
    }

    private java.util.Optional<Team> rosterTeam(List<Long> roster) {
        return findTeamIdByRoster(roster, false).flatMap(teams::findById);
    }

    private java.util.Optional<Team> rosterTeamWithoutName(List<Long> roster) {
        return findTeamIdByRoster(roster, true).flatMap(teams::findById);
    }

    /** Team that already fielded exactly this set of players in one match. */
    private java.util.Optional<Long> findTeamIdByRoster(List<Long> roster, boolean unnamedOnly) {
        if (roster == null || roster.isEmpty()) return java.util.Optional.empty();
        String arr = "{" + roster.stream().sorted().map(String::valueOf).collect(Collectors.joining(",")) + "}";
        List<Long> ids = jdbc.queryForList("""
            SELECT DISTINCT x.team_id FROM (
                SELECT team_id, match_id, array_agg(player_id ORDER BY player_id) AS a
                FROM v_team_match_roster GROUP BY team_id, match_id) x
            WHERE x.a = CAST(:arr AS bigint[])
              AND (:unnamed = false OR NOT EXISTS (SELECT 1 FROM team_names n WHERE n.team_id = x.team_id))
            ORDER BY x.team_id LIMIT 1""", Map.of("arr", arr, "unnamed", unnamedOnly), Long.class);
        return ids.stream().findFirst();
    }
}
