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
        This is a photo of the end-of-match scoreboard of a Rocket League match (the game UI may be in Spanish: PUNTAJE = points,
        GOLES = goals, ASISTENCIAS = assists, PARADAS/SALVADAS = saves, TIROS = shots). The photo may be tilted or have glare.
        Reply with ONLY one JSON object, no text around it:
        {"mode": "2V2" | "3V3" | "4V4" | null, "blueScore": int, "orangeScore": int, "wentOvertime": bool | null,
         "players": [{"playerName": string, "side": "BLUE" | "ORANGE", "points": int, "goals": int, "assists": int,
                      "saves": int, "shots": int, "mvp": bool, "bot": bool}]}
        Rules:
        - List EVERY row of both teams, in the order shown, including rows of computer-controlled bots. A bot row has an "AI"
          icon, no platform icon and no subtitle under the name; give those "bot": true, all others "bot": false.
        - playerName is the name as shown, without a leading clan tag such as "[1144]" and without the subtitle line under it.
        - blueScore and orangeScore are the big team numbers (AZUL is blue, NARANJA is orange). If a team shows no number it has 0.
        - mvp is true only for the row with the star icon.
        - Use the numbers exactly as shown. Never invent a player or a number; if the image is not a scoreboard reply {}.""";

    private static final org.slf4j.Logger log = org.slf4j.LoggerFactory.getLogger(ClaudeVisionReader.class);

    private final ClaudeVisionProperties props;
    private final ObjectMapper mapper;
    private final HttpClient http = HttpClient.newHttpClient();

    public ClaudeVisionReader(ClaudeVisionProperties props, ObjectMapper mapper) { this.props = props; this.mapper = mapper; }

    @Override public String code() { return "CLAUDE_VISION"; }

    @Override
    public Optional<IngestMatchCommand> read(byte[] image, String contentType) {
        if (props.apiKey() == null || props.apiKey().isBlank()) return Optional.empty();
        try {
            ObjectNode body = mapper.createObjectNode().put("model", props.model()).put("max_tokens", 4000);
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
            JsonNode reply = mapper.readTree(res.body());
            JsonNode usage = reply.path("usage");
            log.info("claude vision usage: model={} input_tokens={} output_tokens={}", props.model(),
                    usage.path("input_tokens").asInt(), usage.path("output_tokens").asInt());
            return parse(textOf(reply));
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException(e);
        } catch (java.io.IOException e) {
            throw new IllegalStateException(e);
        }
    }

    /** All text blocks of the reply. Models may put a "thinking" block first, which has no text, so the first block is not enough. */
    static String textOf(JsonNode reply) {
        StringBuilder sb = new StringBuilder();
        for (JsonNode block : reply.path("content")) {
            if ("text".equals(block.path("type").asText())) sb.append(block.path("text").asText(""));
        }
        return sb.toString();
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
