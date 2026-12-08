package com.thursdayrl.screenshots;

import com.thursdayrl.ingestion.IngestMatchCommand;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.stream.Collectors;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

/**
 * Strategy selector for screenshot reading. The engines are plain {@link ScreenshotReader} beans; which ones run, and in
 * what order, comes from app.screenshots.reader. A failing engine is logged and the next one is tried, so no single
 * vendor is required.
 */
@Component
public class ReaderChain {
    private static final Logger log = LoggerFactory.getLogger(ReaderChain.class);

    /** status: NOT_CONFIGURED | NOTHING_READ | DRAFT. reader is the engine that produced the draft. */
    public record Outcome(String status, String reader, IngestMatchCommand draft) {}

    private final List<ScreenshotReader> chain;

    public ReaderChain(ScreenshotProperties props, List<ScreenshotReader> available) {
        Map<String, ScreenshotReader> byCode = available.stream().collect(Collectors.toMap(ScreenshotReader::code, r -> r));
        this.chain = props.readerCodes().stream().map(c -> {
            ScreenshotReader r = byCode.get(c);
            if (r == null) throw new IllegalArgumentException("app.screenshots.reader: unknown engine " + c + " (known: " + byCode.keySet() + ")");
            return r;
        }).filter(r -> !r.code().equals("NONE")).toList();
    }

    public boolean configured() { return !chain.isEmpty(); }

    public Outcome read(byte[] image, String contentType) {
        if (chain.isEmpty()) return new Outcome("NOT_CONFIGURED", null, null);
        for (ScreenshotReader r : chain) {
            try {
                Optional<IngestMatchCommand> d = r.read(image, contentType);
                if (d.isPresent()) return new Outcome("DRAFT", r.code(), d.get());
            } catch (RuntimeException e) {
                log.warn("screenshot reader {} failed: {}", r.code(), e.toString());
            }
        }
        return new Outcome("NOTHING_READ", null, null);
    }
}
