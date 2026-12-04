package com.thursdayrl.ingestion;

import com.thursdayrl.domain.Side;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.List;

public record IngestMatchCommand(
        @NotNull LocalDate playedOn,
        OffsetDateTime playedAt,
        String mode,
        String blueTeamName,
        String orangeTeamName,
        @Min(0) int blueScore,
        @Min(0) int orangeScore,
        Boolean blueLed,
        Boolean orangeLed,
        Boolean wentOvertime,
        boolean championship,
        String notes,
        Long imageAssetId,
        String imageUrl,
        String ingestionSource,
        String externalMatchId,
        @NotEmpty @Valid List<PlayerStatInput> players) {

    public record PlayerStatInput(
            @NotBlank String playerName,
            @NotNull Side side,
            @Min(0) int points,
            @Min(0) int goals,
            @Min(0) int assists,
            @Min(0) int saves,
            @Min(0) int shots,
            @Min(0) int ownGoals,
            boolean mvp) {}
}
