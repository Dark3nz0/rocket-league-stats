package com.thursdayrl.ingestion;

public class DuplicateMatchException extends RuntimeException {
    public DuplicateMatchException(String externalId) {
        super("Match already imported for externalMatchId: " + externalId);
    }
}
