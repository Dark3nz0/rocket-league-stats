package com.thursdayrl.ingestion;

/** Single entry point for every capture channel: manual form, screenshot OCR, BakkesMod, Ballchasing. */
public interface MatchIngestionPort {
    IngestResult ingest(IngestMatchCommand command);

    /** Replaces everything about a match (fix a typo): same rules as {@link #ingest}; a final is crowned again. */
    IngestResult replace(long matchId, IngestMatchCommand command);

    /** Soft delete: the match disappears from every list and statistic but stays in the database. */
    void delete(long matchId);

    /** Undo {@link #delete}. */
    IngestResult restore(long matchId);
}
