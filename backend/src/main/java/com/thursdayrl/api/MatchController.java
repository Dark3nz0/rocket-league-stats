package com.thursdayrl.api;

import com.thursdayrl.assets.AssetService;
import com.thursdayrl.domain.Match;
import com.thursdayrl.champions.ChampionshipService.CrownResult;
import com.thursdayrl.ingestion.IngestMatchCommand;
import com.thursdayrl.ingestion.IngestResult;
import com.thursdayrl.ingestion.MatchIngestionPort;
import com.thursdayrl.repository.MatchRepository;
import jakarta.validation.Valid;
import java.net.URI;
import java.time.LocalDate;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.http.ResponseEntity;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.http.HttpStatus;

@RestController
@RequestMapping("/api/v1/matches")
public class MatchController {

    private final MatchIngestionPort ingestion;
    private final MatchRepository matches;
    private final AssetService assets;

    public MatchController(MatchIngestionPort ingestion, MatchRepository matches, AssetService assets) {
        this.ingestion = ingestion; this.matches = matches; this.assets = assets;
    }

    @PostMapping
    public ResponseEntity<MatchDto> create(@Valid @RequestBody IngestMatchCommand cmd) {
        IngestResult result = ingestion.ingest(cmd);
        Match saved = result.match();
        return ResponseEntity.created(URI.create("/api/v1/matches/" + saved.getId()))
                .body(MatchDto.from(saved, assets.urlFor(saved.getImageAssetId()), result.crowning()));
    }

    /** Replaces the whole match (fixing a typo). Same body and rules as POST; a final is crowned again. */
    @PutMapping("/{id}")
    @Transactional
    public MatchDto replace(@PathVariable long id, @Valid @RequestBody IngestMatchCommand cmd) {
        IngestResult result = ingestion.replace(id, cmd);
        return MatchDto.from(result.match(), assets.urlFor(result.match().getImageAssetId()), result.crowning());
    }

    /** Soft delete: gone from lists and statistics, kept in the database; undo with POST /{id}/restore. */
    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@PathVariable long id) { ingestion.delete(id); }

    @PostMapping("/{id}/restore")
    @Transactional
    public MatchDto restore(@PathVariable long id) {
        IngestResult result = ingestion.restore(id);
        return MatchDto.from(result.match(), assets.urlFor(result.match().getImageAssetId()), result.crowning());
    }

    @GetMapping
    @Transactional(readOnly = true)
    public Page<MatchDto> list(@RequestParam(required = false) LocalDate from,
                               @RequestParam(required = false) LocalDate to,
                               @RequestParam(defaultValue = "false") boolean finalsOnly,
                               @RequestParam(defaultValue = "0") int page,
                               @RequestParam(defaultValue = "20") int size) {
        if (from != null && to != null && from.isAfter(to)) throw new IllegalArgumentException("from must not be after to");
        if ((long) page * Math.min(Math.max(size, 1), 100) > Integer.MAX_VALUE) throw new IllegalArgumentException("page is out of range");
        var pageable = PageRequest.of(page, Math.min(size, 100), Sort.by(Sort.Direction.DESC, "playedOn", "id"));
        return matches.findAll(MatchRepository.filter(from, to, finalsOnly), pageable).map(this::dto);
    }

    @GetMapping("/{id}")
    @Transactional(readOnly = true)
    public MatchDto get(@PathVariable Long id) {
        return matches.findById(id).map(this::dto)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "match " + id));
    }

    private MatchDto dto(Match m) { return MatchDto.from(m, assets.urlFor(m.getImageAssetId()), null); }
}
