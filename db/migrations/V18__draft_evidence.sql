-- A game can have two screenshots (roster at the start, final scoreboard at the end) plus typed corrections.
-- manual_payload = what a person or chat command typed. draft_evidence = what each screenshot said (append only, one row per
-- distinct image). extracted_payload stays the merged result the clients read: typed fields > final scoreboard > roster screenshot.
ALTER TABLE pending_match_uploads ADD COLUMN manual_payload JSONB;
UPDATE pending_match_uploads SET manual_payload = extracted_payload WHERE reader_code IS NULL AND extracted_payload IS NOT NULL;

CREATE TABLE draft_evidence (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    draft_id        BIGINT       NOT NULL REFERENCES pending_match_uploads(id) ON DELETE CASCADE,
    kind            VARCHAR(20)  NOT NULL CHECK (kind IN ('ROSTER', 'SCOREBOARD')),
    image_asset_id  BIGINT       REFERENCES assets(id),
    sha256          VARCHAR(64)  NOT NULL,
    reader_code     VARCHAR(30),
    payload         JSONB,       -- the raw reading, NULL when no reader ran
    created_by      VARCHAR(100),
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    UNIQUE (draft_id, sha256)
);
CREATE INDEX idx_draft_evidence_draft ON draft_evidence (draft_id, kind, id DESC);

-- existing drafts that came from a screenshot become scoreboard evidence
INSERT INTO draft_evidence (draft_id, kind, image_asset_id, sha256, reader_code, payload, created_by)
SELECT p.id, 'SCOREBOARD', p.image_asset_id, COALESCE(a.sha256, 'legacy-' || p.id), p.reader_code, p.extracted_payload, p.requested_by
FROM pending_match_uploads p LEFT JOIN assets a ON a.id = p.image_asset_id
WHERE p.image_asset_id IS NOT NULL;
