package com.thursdayrl.api;

import com.thursdayrl.domain.Player;
import com.thursdayrl.repository.PlayerRepository;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import java.util.List;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/v1/players")
public class PlayerController {

    public record PlayerDto(Long id, String name, boolean active, boolean bot) {}
    public record CreatePlayerRequest(@NotBlank String name, boolean bot) {}

    public record UpdatePlayerRequest(String name, Boolean active) {}
    public record MergeRequest(@jakarta.validation.constraints.NotNull Long intoPlayerId) {}
    public record AliasRequest(@NotBlank String alias) {}

    private final PlayerRepository players;
    private final PlayerService service;
    private final com.thursdayrl.repository.KnownBotNameRepository knownBots;

    public PlayerController(PlayerRepository players, com.thursdayrl.repository.KnownBotNameRepository knownBots, PlayerService service) {
        this.players = players; this.knownBots = knownBots; this.service = service;
    }

    @GetMapping
    public List<PlayerDto> list() {
        return players.findAll().stream().map(p -> new PlayerDto(p.getId(), p.getName(), p.isActive(), p.isBot())).toList();
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public PlayerDto create(@Valid @RequestBody CreatePlayerRequest req) {
        String name = req.name().trim().replaceAll("\\s+", " ");
        if (service.resolve(name).isPresent()) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "player exists: " + name);
        }
        Player p = players.save(new Player(name, req.bot() || knownBots.existsByNameIgnoreCase(name)));
        return new PlayerDto(p.getId(), p.getName(), p.isActive(), p.isBot());
    }

    /** Profile with aliases, number of matches and first/last night. */
    @GetMapping("/{id}")
    public PlayerService.ProfileDto get(@PathVariable long id) { return service.profile(id); }

    /** The player's matches, newest first. */
    @GetMapping("/{id}/matches")
    public List<PlayerService.HistoryDto> history(@PathVariable long id, @RequestParam(defaultValue = "0") int page,
                                                  @RequestParam(defaultValue = "20") int size) {
        return service.history(id, page, size);
    }

    /** Rename and/or deactivate. The old name stays as an alias. */
    @PutMapping("/{id}")
    public PlayerService.ProfileDto update(@PathVariable long id, @RequestBody UpdatePlayerRequest req) {
        return service.update(id, req.name(), req.active());
    }

    /** Moves all stats, championships, logos, ratings and placements of this player into another one and removes this one. */
    @PostMapping("/{id}/merge")
    public PlayerService.ProfileDto merge(@PathVariable long id, @Valid @RequestBody MergeRequest req) {
        return service.merge(id, req.intoPlayerId());
    }

    @PostMapping("/{id}/aliases")
    @ResponseStatus(HttpStatus.CREATED)
    public PlayerService.ProfileDto addAlias(@PathVariable long id, @Valid @RequestBody AliasRequest req) {
        return service.addAliasFor(id, req.alias());
    }

    @DeleteMapping("/{id}/aliases/{alias}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void removeAlias(@PathVariable long id, @PathVariable String alias) { service.removeAliasFor(id, alias); }
}
