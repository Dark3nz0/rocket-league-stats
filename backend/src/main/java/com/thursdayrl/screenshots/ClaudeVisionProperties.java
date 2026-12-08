package com.thursdayrl.screenshots;

import org.springframework.boot.context.properties.ConfigurationProperties;

/** Settings of the CLAUDE_VISION engine. Without an api key the engine reads nothing. */
@ConfigurationProperties(prefix = "app.screenshots.claude")
public record ClaudeVisionProperties(String apiKey, String model, String baseUrl, Integer timeoutSeconds) {
    public ClaudeVisionProperties {
        model = model == null || model.isBlank() ? "claude-sonnet-5-5" : model.trim();
        baseUrl = baseUrl == null || baseUrl.isBlank() ? "https://api.anthropic.com" : baseUrl.trim().replaceAll("/+$", "");
        timeoutSeconds = timeoutSeconds == null || timeoutSeconds < 1 ? 60 : timeoutSeconds;
    }
}
