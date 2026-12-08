package com.thursdayrl.screenshots;

import com.thursdayrl.ingestion.IngestMatchCommand;
import java.util.Optional;
import org.springframework.stereotype.Component;

/** Placeholder until an engine is plugged in (capture phase, tasks C-*). */
@Component
public class NoReader implements ScreenshotReader {
    @Override public String code() { return "NONE"; }
    @Override public Optional<IngestMatchCommand> read(byte[] image, String contentType) { return Optional.empty(); }
}
