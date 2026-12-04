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

    private final PlayerRepository players;
    private final com.thursdayrl.repository.KnownBotNameRepository knownBots;

    public PlayerController(PlayerRepository players, com.thursdayrl.repository.KnownBotNameRepository knownBots) {
        this.players = players; this.knownBots = knownBots;
    }

    @GetMapping
    public List<PlayerDto> list() {
        return players.findAll().stream().map(p -> new PlayerDto(p.getId(), p.getName(), p.isActive(), p.isBot())).toList();
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public PlayerDto create(@Valid @RequestBody CreatePlayerRequest req) {
        String name = req.name().trim().replaceAll("\\s+", " ");
        if (players.findByNameIgnoreCase(name).isPresent()) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "player exists: " + name);
        }
        Player p = players.save(new Player(name, req.bot() || knownBots.existsByNameIgnoreCase(name)));
        return new PlayerDto(p.getId(), p.getName(), p.isActive(), p.isBot());
    }
}
