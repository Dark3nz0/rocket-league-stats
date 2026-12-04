package com.thursdayrl.api;

import com.thursdayrl.records.RecordsService;
import com.thursdayrl.records.RecordsService.RecordDto;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/records")
public class RecordsController {

    public record ClaimRequest(BigDecimal value, String text, String holder, Long playerId, LocalDate achievedOn, String notes) {}

    private final RecordsService records;

    public RecordsController(RecordsService records) { this.records = records; }

    /** source = DERIVED | NEEDS_DEFINITION | NEEDS_DATA (optional filter). */
    @GetMapping public List<RecordDto> all(@RequestParam(required = false) String source) { return records.all(source); }

    /** Hand-enter a record value (the only way for records the system cannot compute yet). */
    @PostMapping("/{code}/claims")
    @ResponseStatus(HttpStatus.CREATED)
    public void claim(@PathVariable String code, @RequestBody ClaimRequest req) {
        records.addClaim(code, req.value(), req.text(), req.holder(), req.playerId(), req.achievedOn(), req.notes());
    }
}
