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
        /** la final final of the session; needs a winner. Its winner is crowned (see {@link Crowning}). */
        boolean finalMatch,
        String notes,
        Long imageAssetId,
        String imageUrl,
        String ingestionSource,
        String externalMatchId,
        @NotEmpty List<@NotNull @Valid PlayerStatInput> players,
        /** only used when finalMatch = true: name / logo / scene for the winning team if it has none yet */
        @Valid Crowning crowning) {

    /** A blank external id means "none" (two blank ids must not collide on the unique index). */
    public IngestMatchCommand {
        if (externalMatchId != null) { externalMatchId = externalMatchId.trim(); if (externalMatchId.isEmpty()) externalMatchId = null; }
    }

    public record Crowning(String teamName, Long logoAssetId, String logoUrl, Long sceneAssetId, String sceneUrl) {}

    public record PlayerStatInput(
            @NotBlank String playerName,
            @NotNull Side side,
            @Min(0) int points,
            @Min(0) int goals,
            @Min(0) int assists,
            @Min(0) int saves,
            @Min(0) int shots,
            @Min(0) int ownGoals,
            boolean mvp,
            /** true when this participant is an AI bot (tracked individually, not part of the team) */
            boolean bot) {}
}
