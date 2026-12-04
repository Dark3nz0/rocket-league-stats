package com.thursdayrl.ingestion;

/** Single entry point for every capture channel: manual form, screenshot OCR, BakkesMod, Ballchasing. */
public interface MatchIngestionPort {
    IngestResult ingest(IngestMatchCommand command);
}
