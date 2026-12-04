package com.thursdayrl.ingestion;

import com.thursdayrl.domain.Match;

/** Single entry point for every capture channel: manual form, screenshot OCR, BakkesMod, Ballchasing. */
public interface MatchIngestionPort {
    Match ingest(IngestMatchCommand command);
}
