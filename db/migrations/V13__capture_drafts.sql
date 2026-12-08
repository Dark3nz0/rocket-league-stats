-- Capture channels (Discord bot, mobile page): a stored screenshot becomes a persistent draft.
-- external_ref (e.g. 'discord:<message id>') stops the same chat message from being stored twice.
INSERT INTO ingestion_sources (code) VALUES ('DISCORD'), ('MOBILE_APP');

ALTER TABLE pending_match_uploads
    ADD COLUMN external_ref  VARCHAR(150) UNIQUE,
    ADD COLUMN source        VARCHAR(30) NOT NULL DEFAULT 'SCREENSHOT' REFERENCES ingestion_sources(code),
    ADD COLUMN reader_code   VARCHAR(30),     -- engine that produced extracted_payload; NULL when typed by a person
    ADD COLUMN requested_by  VARCHAR(100),    -- X-Actor of the upload
    ADD COLUMN updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW();
