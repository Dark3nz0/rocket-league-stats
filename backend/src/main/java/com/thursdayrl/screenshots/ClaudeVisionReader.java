package com.thursdayrl.screenshots;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.thursdayrl.ingestion.IngestMatchCommand;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.Base64;
import java.util.Optional;
import org.springframework.stereotype.Component;

/** Reader engine backed by a Claude vision model. One interchangeable {@link ScreenshotReader}; nothing else depends on it. */
@Component
public class ClaudeVisionReader implements ScreenshotReader {
    static final String PROMPT = """
        This is the end-of-match scoreboard of a Rocket League match. Reply with ONLY one JSON object, no text around it:
        {"mode": "2V2" | "3V3" | "4V4" | null, "blueScore": int, "orangeScore": int, "wentOvertime": bool | null,
         "players": [{"playerName": string, "side": "BLUE" | "ORANGE", "points": int, "goals": int, "assists": int,
                      "saves": int, "shots": int, "mvp": bool, "bot": false}]}
        Use the numbers exactly as shown. Never invent a player or a number; if the image is not a scoreboard reply {}.""";

    private final ClaudeVisionProperties props;
    private final ObjectMapper mapper;
    private final HttpClient http = HttpClient.newHttpClient();

    public ClaudeVisionReader(ClaudeVisionProperties props, ObjectMapper mapper) { this.props = props; this.mapper = mapper; }

    @Override public String code() { return "CLAUDE_VISION"; }

    @Override
    public Optional<IngestMatchCommand> read(byte[] image, String contentType) {
        if (props.apiKey() == null || props.apiKey().isBlank()) return Optional.empty();
        try {
            ObjectNode body = mapper.createObjectNode().put("model", props.model()).put("max_tokens", 2000);
            ObjectNode content = body.putArray("messages").addObject().put("role", "user");
            var parts = content.putArray("content");
            ObjectNode img = parts.addObject().put("type", "image").putObject("source");
            img.put("type", "base64").put("media_type", contentType).put("data", Base64.getEncoder().encodeToString(image));
            parts.addObject().put("type", "text").put("text", PROMPT);
            HttpRequest req = HttpRequest.newBuilder(URI.create(props.baseUrl() + "/v1/messages"))
                    .timeout(Duration.ofSeconds(props.timeoutSeconds()))
                    .header("x-api-key", props.apiKey()).header("anthropic-version", "2023-06-01")
                    .header("content-type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString(mapper.writeValueAsString(body))).build();
            HttpResponse<String> res = http.send(req, HttpResponse.BodyHandlers.ofString());
            if (res.statusCode() / 100 != 2) throw new IllegalStateException("vision API status " + res.statusCode());
            return parse(mapper.readTree(res.body()).path("content").path(0).path("text").asText(""));
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException(e);
        } catch (java.io.IOException e) {
            throw new IllegalStateException(e);
        }
    }

    /** The model's reply to a draft; empty when it is not a usable scoreboard. Visible for tests. */
    Optional<IngestMatchCommand> parse(String text) throws java.io.IOException {
        int a = text.indexOf('{'), b = text.lastIndexOf('}');
        if (a < 0 || b <= a) return Optional.empty();
        JsonNode n = mapper.readTree(text.substring(a, b + 1));
        if (!n.has("players") || n.path("players").isEmpty()) return Optional.empty();
        return Optional.of(mapper.treeToValue(n, IngestMatchCommand.class));
    }
}
