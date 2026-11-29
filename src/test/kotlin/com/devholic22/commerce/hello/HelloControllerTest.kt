package com.devholic22.commerce.hello

import org.assertj.core.api.Assertions.assertThat
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc
import org.springframework.http.HttpStatus
import org.springframework.http.MediaType
import org.springframework.test.web.servlet.assertj.MockMvcTester

@SpringBootTest
@AutoConfigureMockMvc
class HelloControllerTest(
    @Autowired private val mvc: MockMvcTester,
) {
    @Test
    fun `GET 루트 경로는 Hello World 문자열을 반환한다`() {
        val result = mvc.get().uri("/").exchange()

        assertThat(result).hasStatus(HttpStatus.OK)
        assertThat(result).hasContentTypeCompatibleWith(MediaType.TEXT_PLAIN)
        assertThat(result).hasBodyTextEqualTo("Hello World")
    }
}
