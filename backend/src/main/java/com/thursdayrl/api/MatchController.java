package com.thursdayrl.api;

import com.thursdayrl.domain.Match;
import com.thursdayrl.ingestion.IngestMatchCommand;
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

    public MatchController(MatchIngestionPort ingestion, MatchRepository matches) {
        this.ingestion = ingestion; this.matches = matches;
    }

    @PostMapping
    public ResponseEntity<MatchDto> create(@Valid @RequestBody IngestMatchCommand cmd) {
        Match saved = ingestion.ingest(cmd);
        return ResponseEntity.created(URI.create("/api/v1/matches/" + saved.getId())).body(MatchDto.from(saved));
    }

    @GetMapping
    @Transactional(readOnly = true)
    public Page<MatchDto> list(@RequestParam(required = false) LocalDate from,
                               @RequestParam(required = false) LocalDate to,
                               @RequestParam(defaultValue = "0") int page,
                               @RequestParam(defaultValue = "20") int size) {
        var pageable = PageRequest.of(page, Math.min(size, 100), Sort.by(Sort.Direction.DESC, "playedOn", "id"));
        return matches.search(from, to, pageable).map(MatchDto::from);
    }

    @GetMapping("/{id}")
    @Transactional(readOnly = true)
    public MatchDto get(@PathVariable Long id) {
        return matches.findById(id).map(MatchDto::from)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "match " + id));
    }
}
