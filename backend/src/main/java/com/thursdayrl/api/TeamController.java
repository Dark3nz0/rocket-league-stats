package com.thursdayrl.api;

import com.thursdayrl.teams.TeamService;
import com.thursdayrl.teams.TeamService.*;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import java.time.LocalDate;
import java.util.List;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/teams")
public class TeamController {

    public record RenameRequest(@NotBlank String name, @NotNull LocalDate effectiveFrom) {}
    /** give assetId (uploaded via POST /assets) or imageUrl (external link) */
    public record AddLogoRequest(@NotBlank String kind, Long assetId, String imageUrl, String description,
                                 @NotNull LocalDate validFrom) {}

    private final TeamService teams;

    public TeamController(TeamService teams) { this.teams = teams; }

    @GetMapping public List<TeamDto> list() { return teams.list(); }

    @GetMapping("/{id}/names") public List<NameDto> names(@PathVariable long id) { return teams.names(id); }

    /** Corrects the dates of one name; omit datesEstimated (or false) when the dates are real. */
    @PutMapping("/{id}/names/{nameId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void setNameDates(@PathVariable long id, @PathVariable long nameId, @RequestBody DatesRequest req) {
        teams.setNameDates(id, nameId, req.validFrom(), req.validTo(), req.estimated());
    }

    @PostMapping("/{id}/rename")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void rename(@PathVariable long id, @Valid @RequestBody RenameRequest req) {
        teams.rename(id, req.name(), req.effectiveFrom());
    }

    @GetMapping("/{id}/logos") public List<LogoDto> logos(@PathVariable long id) { return teams.logos(id); }

    /** Corrects the dates of one logo; omit datesEstimated (or false) when the dates are real. */
    @PutMapping("/{id}/logos/{logoId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void setLogoDates(@PathVariable long id, @PathVariable long logoId, @RequestBody DatesRequest req) {
        teams.setLogoDates(id, logoId, req.validFrom(), req.validTo(), req.estimated());
    }

    @PostMapping("/{id}/logos")
    @ResponseStatus(HttpStatus.CREATED)
    public void addLogo(@PathVariable long id, @Valid @RequestBody AddLogoRequest req) {
        if (req.assetId() == null && (req.imageUrl() == null || req.imageUrl().isBlank())) {
            throw new IllegalArgumentException("assetId or imageUrl is required");
        }
        teams.addLogo(id, req.kind(), req.assetId(), req.imageUrl(), req.description(), req.validFrom());
    }

    /** Teams missing an active LOGO or SCENE (every team should have both). */
    @GetMapping("/logo-gaps") public List<LogoGapDto> gaps() { return teams.logoGaps(); }
}
