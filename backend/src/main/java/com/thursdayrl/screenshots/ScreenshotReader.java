package com.thursdayrl.screenshots;

import com.thursdayrl.ingestion.IngestMatchCommand;
import java.util.Optional;

/** Reads a scoreboard screenshot into a draft match. One implementation per engine (OCR, vision model...). */
public interface ScreenshotReader {
    /** matches app.screenshots.reader */
    String code();

    /** Empty when nothing could be read; the draft is never saved by itself. */
    Optional<IngestMatchCommand> read(byte[] image, String contentType);
}
