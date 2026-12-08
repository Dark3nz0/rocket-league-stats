package com.thursdayrl.screenshots;

import java.util.Arrays;
import java.util.List;
import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * app.screenshots.mode: STORE_ONLY (keep the screenshot, a person types the match) or READ_AND_STORE (also try to read
 * the scoreboard and return a draft to confirm). app.screenshots.reader is an ordered, comma separated list of engine
 * codes (for example "CLAUDE_VISION,NONE"): each is tried in turn and the first one that returns a draft wins, so an
 * engine can be swapped or backed up by another by configuration only. NONE means no engine.
 */
@ConfigurationProperties(prefix = "app.screenshots")
public record ScreenshotProperties(String mode, String reader) {
    public ScreenshotProperties {
        mode = mode == null || mode.isBlank() ? "STORE_ONLY" : mode.trim().toUpperCase();
        reader = reader == null || reader.isBlank() ? "NONE" : reader.trim().toUpperCase();
        if (!mode.equals("STORE_ONLY") && !mode.equals("READ_AND_STORE")) {
            throw new IllegalArgumentException("app.screenshots.mode must be STORE_ONLY or READ_AND_STORE");
        }
    }

    public List<String> readerCodes() {
        return Arrays.stream(reader.split(",")).map(String::trim).filter(s -> !s.isEmpty()).toList();
    }
}
