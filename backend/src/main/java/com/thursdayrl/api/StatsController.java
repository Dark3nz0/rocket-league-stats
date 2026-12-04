package com.thursdayrl.api;

import com.thursdayrl.stats.PlayerLeaderboardDto;
import com.thursdayrl.stats.StatsQueryRepository;
import java.time.LocalDate;
import java.util.List;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/stats")
public class StatsController {

    private final StatsQueryRepository stats;

    public StatsController(StatsQueryRepository stats) { this.stats = stats; }

    /** all-time: no params; season: ?year=2026; custom: ?from=&to= (year wins when given). */
    @GetMapping("/players")
    public List<PlayerLeaderboardDto> players(@RequestParam(required = false) Integer year,
                                              @RequestParam(required = false) LocalDate from,
                                              @RequestParam(required = false) LocalDate to) {
        if (year != null) { from = LocalDate.of(year, 1, 1); to = LocalDate.of(year, 12, 31); }
        return stats.playerLeaderboard(from, to);
    }
}
