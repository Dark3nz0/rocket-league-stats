package com.thursdayrl.config;

import com.fasterxml.jackson.core.JsonParser;
import com.fasterxml.jackson.databind.DeserializationContext;
import com.fasterxml.jackson.databind.JsonDeserializer;
import com.fasterxml.jackson.databind.module.SimpleModule;
import com.fasterxml.jackson.datatype.jsr310.deser.LocalDateDeserializer;
import java.io.IOException;
import java.time.LocalDate;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.format.Formatter;
import org.springframework.format.FormatterRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/** Dates with an absurd year (0001, 9999) are a typo, not a match day: JSON bodies and query/path dates accept 1900..2100 only. */
@Configuration
public class DateRangeConfig implements WebMvcConfigurer {
    public static final int MIN_YEAR = 1900;
    public static final int MAX_YEAR = 2100;

    public static LocalDate check(LocalDate d) {
        if (d.getYear() < MIN_YEAR || d.getYear() > MAX_YEAR)
            throw new IllegalArgumentException("date " + d + " is out of range: the year must be between " + MIN_YEAR + " and " + MAX_YEAR);
        return d;
    }

    @Bean
    com.fasterxml.jackson.databind.Module boundedLocalDate() {
        SimpleModule m = new SimpleModule("boundedLocalDate");
        m.addDeserializer(LocalDate.class, new JsonDeserializer<LocalDate>() {
            @Override
            public LocalDate deserialize(JsonParser p, DeserializationContext ctx) throws IOException {
                LocalDate d = LocalDateDeserializer.INSTANCE.deserialize(p, ctx);
                if (d != null && (d.getYear() < MIN_YEAR || d.getYear() > MAX_YEAR))
                    return (LocalDate) ctx.handleWeirdStringValue(LocalDate.class, d.toString(),
                            "the year must be between %d and %d", MIN_YEAR, MAX_YEAR);
                return d;
            }
        });
        return m;
    }

    @Override
    public void addFormatters(FormatterRegistry registry) {
        registry.addFormatter(new Formatter<LocalDate>() {
            @Override public LocalDate parse(String text, java.util.Locale l) { return check(LocalDate.parse(text.trim())); }
            @Override public String print(LocalDate d, java.util.Locale l) { return d.toString(); }
        });
    }
}
