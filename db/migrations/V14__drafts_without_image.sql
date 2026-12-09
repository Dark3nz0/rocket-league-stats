-- A capture draft can now exist before its photo (chat or phone entry types the match first, the image arrives later).
ALTER TABLE pending_match_uploads ALTER COLUMN image_asset_id DROP NOT NULL;
