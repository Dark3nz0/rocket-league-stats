package com.thursdayrl.screenshots;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.thursdayrl.ingestion.IngestMatchCommand;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

/**
 * Reader engine backed by the local Python OCR service (ocr-py/server.py): no API key, no cost per photo. The service answers
 * {"draft": {...}|null, "flags": [...], "engine": "..."}; the draft has the same shape the Claude reader produces. One more
 * interchangeable {@link ScreenshotReader}; nothing else depends on it.
 */
@Component
public class PythonOcrReader implements ScreenshotReader {
    private static final Logger log = LoggerFactory.getLogger(PythonOcrReader.class);

    private final PythonOcrProperties props;
    private final ObjectMapper mapper;
    private final HttpClient http = HttpClient.newBuilder().version(HttpClient.Version.HTTP_1_1).build();   // the Python service speaks HTTP/1.1 only

    public PythonOcrReader(PythonOcrProperties props, ObjectMapper mapper) { this.props = props; this.mapper = mapper; }

    @Override public String code() { return "PYTHON_OCR"; }

    @Override
    public Optional<IngestMatchCommand> read(byte[] image, String contentType) {
        try {
            HttpRequest req = HttpRequest.newBuilder(URI.create(props.url() + "/read"))
                    .timeout(Duration.ofSeconds(props.timeoutSeconds()))
                    .header("Content-Type", contentType == null ? "image/jpeg" : contentType)
                    .POST(HttpRequest.BodyPublishers.ofByteArray(image)).build();
            HttpResponse<String> res = http.send(req, HttpResponse.BodyHandlers.ofString());
            if (res.statusCode() / 100 != 2) throw new IllegalStateException("python ocr status " + res.statusCode());
            return parse(res.body());
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException(e);
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    /** The service's answer to a draft; empty when nothing was read, or when flagged and rejectNeedsReview is on. Visible for tests. */
    Optional<IngestMatchCommand> parse(String body) throws IOException {
        JsonNode n = mapper.readTree(body);
        List<String> flags = new ArrayList<>();
        n.path("flags").forEach(f -> flags.add(f.asText()));
        JsonNode draft = n.path("draft");
        if (draft.isMissingNode() || draft.isNull() || draft.path("players").isEmpty()) return Optional.empty();
        if (!flags.isEmpty()) log.info("python ocr: reading needs review: {}", flags);
        if (props.rejectNeedsReview() && !flags.isEmpty()) return Optional.empty();
        return Optional.of(mapper.treeToValue(draft, IngestMatchCommand.class));
    }
}
