package com.thursdayrl.api;

import com.thursdayrl.domain.KnownBotName;
import com.thursdayrl.repository.KnownBotNameRepository;
import com.thursdayrl.repository.PlayerRepository;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotEmpty;
import java.util.List;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.http.HttpStatus;

/** Registry of Rocket League bot names. A player created with a registered name is a bot automatically. */
@RestController
@RequestMapping("/api/v1/admin/bots")
public class BotAdminController {

    public record RegisterBotsRequest(@NotEmpty List<String> names) {}
    public record RegisterBotsResponse(int added, int alreadyKnown) {}

    private final KnownBotNameRepository known;
    private final PlayerRepository players;

    public BotAdminController(KnownBotNameRepository known, PlayerRepository players) {
        this.known = known; this.players = players;
    }

    @GetMapping
    public List<String> list() { return known.findAll().stream().map(KnownBotName::getName).sorted().toList(); }

    @PostMapping
    @Transactional
    public RegisterBotsResponse register(@Valid @RequestBody RegisterBotsRequest req) {
        int added = 0, existing = 0;
        for (String raw : req.names()) {
            String name = raw == null ? "" : raw.trim().replaceAll("\\s+", " ");
            if (name.isEmpty()) continue;
            if (known.existsByNameIgnoreCase(name)) { existing++; continue; }
            if (players.findByNameIgnoreCase(name).filter(p -> !p.isBot()).isPresent()) {
                throw new ResponseStatusException(HttpStatus.CONFLICT, "'" + name + "' already exists as a human player");
            }
            known.save(new KnownBotName(name));
            added++;
        }
        return new RegisterBotsResponse(added, existing);
    }
}
