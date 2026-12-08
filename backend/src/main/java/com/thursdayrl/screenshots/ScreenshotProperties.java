package com.thursdayrl.screenshots;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * app.screenshots.mode: STORE_ONLY (keep the screenshot, a person types the match) or READ_AND_STORE (also try to read
 * the scoreboard and return a draft to confirm). app.screenshots.reader picks the engine for READ_AND_STORE; NONE
 * means no engine is installed yet, so a draft is never produced.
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
}
