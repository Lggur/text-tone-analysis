package ru.tone;

import io.micrometer.core.instrument.MeterRegistry;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.http.HttpStatus;

@SpringBootApplication
@RestController
public class Tone {
    private final Classifier model = new Classifier();
    private final MeterRegistry metrics;

    public Tone(MeterRegistry metrics) {
        this.metrics = metrics;
    }

    public static void main(String[] args) {
        SpringApplication.run(Tone.class, args);
    }

    public record Result(String sentiment) {}

    @GetMapping("/api/sentiment")
    public Result predict(@RequestParam String text) {
        if (text.isBlank() || text.length() > 1000) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    "Ожидается непустой текст длиной до 1000 символов");
        }
        String label = model.predict(text);
        metrics.counter("tone_predictions", "sentiment", label).increment();
        return new Result(label);
    }
}
