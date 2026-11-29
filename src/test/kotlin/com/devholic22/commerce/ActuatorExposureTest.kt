package com.devholic22.commerce

import org.assertj.core.api.Assertions.assertThat
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc
import org.springframework.http.HttpStatus
import org.springframework.test.web.servlet.assertj.MockMvcTester

@SpringBootTest
@AutoConfigureMockMvc
class ActuatorExposureTest(
    @Autowired private val mvc: MockMvcTester,
) {
    @Test
    fun `health 엔드포인트는 UP 상태를 반환한다`() {
        val result = mvc.get().uri("/actuator/health").exchange()

        assertThat(result).hasStatus(HttpStatus.OK)
        assertThat(result).bodyJson().extractingPath("$.status").isEqualTo("UP")
    }

    @Test
    fun `health 외의 actuator 엔드포인트는 노출되지 않는다`() {
        val result = mvc.get().uri("/actuator/env").exchange()

        assertThat(result).hasStatus(HttpStatus.NOT_FOUND)
    }
}
