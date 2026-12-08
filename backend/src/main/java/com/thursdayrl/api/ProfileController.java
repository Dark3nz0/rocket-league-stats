package com.thursdayrl.api;

import com.thursdayrl.profile.ProfileService;
import com.thursdayrl.profile.ProfileService.*;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

/** Skill grades and logos of players. */
@RestController
@RequestMapping("/api/v1")
public class ProfileController {

    public record RateRequest(@NotNull LocalDate ratedOn, @NotEmpty Map<String, Integer> ratings) {}
    public record AddPlayerLogoRequest(String kind, Long assetId, String imageUrl, String description,
                                       @NotNull LocalDate validFrom) {}

    private final ProfileService profile;

    public ProfileController(ProfileService profile) { this.profile = profile; }

    @GetMapping("/skills") public List<SkillDto> skills() { return profile.skills(); }

    @GetMapping("/players/{id}/skills")
    public List<RatingDto> ratings(@PathVariable long id, @RequestParam(defaultValue = "false") boolean history) {
        return profile.ratings(id, history);
    }

    @PutMapping("/players/{id}/skills")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void rate(@PathVariable long id, @Valid @RequestBody RateRequest req) {
        profile.rate(id, req.ratedOn(), req.ratings());
    }

    @GetMapping("/players/{id}/logos") public List<PlayerLogoDto> logos(@PathVariable long id) { return profile.logos(id); }

    /** Corrects the dates of one logo; omit datesEstimated (or false) when the dates are real. */
    @PutMapping("/players/{id}/logos/{logoId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void setLogoDates(@PathVariable long id, @PathVariable long logoId, @RequestBody DatesRequest req) {
        profile.setLogoDates(id, logoId, req.validFrom(), req.validTo(), req.estimated());
    }

    @PostMapping("/players/{id}/logos")
    @ResponseStatus(HttpStatus.CREATED)
    public void addLogo(@PathVariable long id, @Valid @RequestBody AddPlayerLogoRequest req) {
        if (req.assetId() == null && (req.imageUrl() == null || req.imageUrl().isBlank())) {
            throw new IllegalArgumentException("assetId or imageUrl is required");
        }
        profile.addLogo(id, req.kind() == null ? "LOGO" : req.kind(), req.assetId(), req.imageUrl(),
                req.description(), req.validFrom());
    }
}
