package ru.tone;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
class ToneTest {
    @Autowired MockMvc api;

    @ParameterizedTest
    @CsvSource({"hello,positive", "ОТЛИЧНО!,positive", "ужасно,negative",
                "bad,negative", "заказ пришёл,neutral", "xyz,neutral", "love hate,neutral"})
    void predicts(String text, String expected) throws Exception {
        api.perform(get("/api/sentiment").param("text", text))
           .andExpect(status().isOk()).andExpect(jsonPath("$.sentiment").value(expected));
    }

    @Test
    void rejectsInvalidInput() throws Exception {
        api.perform(get("/api/sentiment")).andExpect(status().isBadRequest());
        for (var text : new String[]{" ", "я".repeat(1001)}) {
            api.perform(get("/api/sentiment").param("text", text)).andExpect(status().isBadRequest());
        }
    }
}
