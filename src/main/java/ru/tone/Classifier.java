package ru.tone;

import java.util.*;

final class Classifier {
    private final Map<String, Map<String, Double>> weights = new TreeMap<>();

    Classifier() {
        var corpus = Map.of(
            "positive", "привет спасибо отлично хорошо люблю рад супер прекрасно нравится круто класс замечательно hello thanks good great love happy excellent perfect",
            "negative", "плохо ужасно ненавижу грустно отвратительно разочарован ужас ошибка сломан кошмар плохо обидно bad awful hate sad broken terrible poor horrible",
            "neutral", "сегодня завтра заказ пришёл день время встреча доставка дома стол товар утро today tomorrow order arrived time table morning delivery"
        );
        var vocabulary = new HashSet<String>();
        corpus.values().forEach(row -> vocabulary.addAll(Arrays.asList(row.split(" "))));
        corpus.forEach((label, row) -> {
            var tokens = Arrays.asList(row.split(" "));
            var scores = new HashMap<String, Double>();
            for (String word : vocabulary) {
                double count = Collections.frequency(tokens, word);
                scores.put(word, Math.log((count + 1) / (tokens.size() + vocabulary.size())));
            }
            weights.put(label, Map.copyOf(scores));
        });
    }

    String predict(String text) {
        var tokens = text.toLowerCase(Locale.ROOT).split("[^\\p{L}]+");
        double best = Double.NEGATIVE_INFINITY;
        String result = "neutral";
        for (var entry : weights.entrySet()) {
            double score = 0;
            for (String word : tokens) {
                score += entry.getValue().getOrDefault(word, 0.0);
            }
            if (score > best) {
                result = entry.getKey();
                best = score;
            } else if (score == best) {
                result = "neutral";
            }
        }
        return result;
    }
}
