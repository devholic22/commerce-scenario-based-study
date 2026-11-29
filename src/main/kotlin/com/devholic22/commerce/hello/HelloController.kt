package com.devholic22.commerce.hello

import org.springframework.http.MediaType
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.RestController

@RestController
class HelloController {
    @GetMapping("/", produces = [MediaType.TEXT_PLAIN_VALUE])
    fun hello(): String = "Hello World"
}
