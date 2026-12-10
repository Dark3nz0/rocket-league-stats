package com.thursdayrl.api;

import com.thursdayrl.stats.PlayerLeaderboardDto;
import com.thursdayrl.stats.StatsQueryRepository;
import com.thursdayrl.stats.StatsFilter;
import java.time.LocalDate;
import java.util.List;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/stats")
public class StatsController {

    private final StatsQueryRepository stats;
    private final com.thursdayrl.champions.ChampionshipService champions;

    public StatsController(StatsQueryRepository stats, com.thursdayrl.champions.ChampionshipService champions) {
        this.stats = stats; this.champions = champions;
    }

    /** all-time: no params; season: ?year=2026; custom: ?from=&to= (year wins when given). */
    @GetMapping("/players")
    public List<PlayerLeaderboardDto> players(@RequestParam(required = false) Integer year,
                                              @RequestParam(required = false) LocalDate from,
                                              @RequestParam(required = false) LocalDate to,
                                              @RequestParam(defaultValue = "EXCLUDE") String bots,
                                              @RequestParam(required = false) String mode,
                                              @RequestParam(defaultValue = "false") boolean finalsOnly,
                                              @RequestParam(required = false) String side,
                                              @RequestParam(required = false) Integer quarter,
                                              @RequestParam(required = false) Integer lastSessions) {
        if (year != null) { checkYear(year); from = LocalDate.of(year, 1, 1); to = LocalDate.of(year, 12, 31); }
        return stats.playerLeaderboard(StatsFilter.of(from, to, mode, finalsOnly, side, quarter, lastSessions), bots);
    }

    /** Per week / quarter / year with change vs previous period. type = WEEK | QUARTER | YEAR */
    @GetMapping("/players/periods")
    public List<java.util.Map<String, Object>> playerPeriods(@RequestParam(defaultValue = "WEEK") String type,
                                                                 @RequestParam(defaultValue = "EXCLUDE") String bots) {
        return stats.playerPeriods(type, bots);
    }

    @GetMapping("/teams")
    public List<java.util.Map<String, Object>> teams(@RequestParam(required = false) Integer year,
                                                     @RequestParam(required = false) LocalDate from,
                                                     @RequestParam(required = false) LocalDate to,
                                                     @RequestParam(required = false) String mode,
                                                     @RequestParam(defaultValue = "false") boolean finalsOnly,
                                                     @RequestParam(required = false) String side,
                                                     @RequestParam(required = false) Integer quarter,
                                                     @RequestParam(required = false) Integer lastSessions) {
        if (year != null) { checkYear(year); from = LocalDate.of(year, 1, 1); to = LocalDate.of(year, 12, 31); }
        return stats.teamTotals(StatsFilter.of(from, to, mode, finalsOnly, side, quarter, lastSessions));
    }

    @GetMapping("/teams/periods")
    public List<java.util.Map<String, Object>> teamPeriods(@RequestParam(defaultValue = "WEEK") String type) {
        return stats.teamPeriods(type);
    }

    /** Finals only ("la final final"): finals reached / won per team. year or from/to optional. */
    @GetMapping("/finals/teams")
    public List<java.util.Map<String, Object>> finalsByTeam(@RequestParam(required = false) Integer year,
                                                            @RequestParam(required = false) LocalDate from,
                                                            @RequestParam(required = false) LocalDate to) {
        if (year != null) { checkYear(year); from = LocalDate.of(year, 1, 1); to = LocalDate.of(year, 12, 31); }
        if (from != null && to != null && from.isAfter(to)) throw new IllegalArgumentException("from must not be after to");
        return stats.finalsByTeam(from, to);
    }

    @GetMapping("/finals/players")
    public List<java.util.Map<String, Object>> finalsByPlayer(@RequestParam(required = false) Integer year,
                                                              @RequestParam(required = false) LocalDate from,
                                                              @RequestParam(required = false) LocalDate to,
                                                              @RequestParam(defaultValue = "EXCLUDE") String bots) {
        if (year != null) { checkYear(year); from = LocalDate.of(year, 1, 1); to = LocalDate.of(year, 12, 31); }
        if (from != null && to != null && from.isAfter(to)) throw new IllegalArgumentException("from must not be after to");
        return stats.finalsByPlayer(from, to, bots);
    }

    private static void checkYear(int year) {
        if (year < 1 || year > 9999) throw new IllegalArgumentException("year must be between 1 and 9999");
    }

    /** Champions whose team still needs a name, logo or scene. */
    @GetMapping("/finals/crowning-todo")
    public List<java.util.Map<String, Object>> crowningTodo() { return champions.incomplete(); }
}
