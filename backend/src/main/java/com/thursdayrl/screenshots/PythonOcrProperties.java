package com.thursdayrl.screenshots;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Settings of the PYTHON_OCR engine: the local OCR service in ocr-py/ (container "ocr"). With rejectNeedsReview the engine answers
 * "nothing read" when the service flags the reading as suspicious, so the next reader in the chain (for example CLAUDE_VISION) runs.
 */
@ConfigurationProperties(prefix = "app.screenshots.python-ocr")
public record PythonOcrProperties(String url, Integer timeoutSeconds, Boolean rejectNeedsReview) {
    public PythonOcrProperties {
        url = url == null || url.isBlank() ? "http://ocr:8000" : url.trim().replaceAll("/+$", "");
        timeoutSeconds = timeoutSeconds == null || timeoutSeconds < 1 ? 120 : timeoutSeconds;
        rejectNeedsReview = rejectNeedsReview != null && rejectNeedsReview;
    }
}
