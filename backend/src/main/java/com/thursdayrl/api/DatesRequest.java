package com.thursdayrl.api;

import io.swagger.v3.oas.annotations.media.Schema;
import java.time.LocalDate;

/** New validity dates of a name or logo. A date someone supplies is a real date unless it is flagged as an estimate. */
public record DatesRequest(
        @Schema(description = "First day the name or logo applies; null = since the beginning") LocalDate validFrom,
        @Schema(description = "Day it stops applying (exclusive); null = still current") LocalDate validTo,
        @Schema(description = "Send true only to store the dates as an estimate; omitted or false marks them as real")
        Boolean datesEstimated) {

    public DatesRequest {
        if (validFrom != null && validTo != null && !validTo.isAfter(validFrom)) {
            throw new IllegalArgumentException("validTo must be after validFrom");
        }
    }

    public boolean estimated() { return Boolean.TRUE.equals(datesEstimated); }
}
