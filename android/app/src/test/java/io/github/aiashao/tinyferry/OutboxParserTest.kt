package io.github.aiashao.tinyferry

import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class OutboxParserTest {
    @Test
    fun parsesPendingFiles() {
        val files = parseOutbox(
            """[{"id":"021edb24-77b6-40d7-844d-9069e046a7e5","name":"photo.png","size":123,"mimeType":"image/png"}]""",
        )
        assertEquals(
            listOf(
                PendingMacFile(
                    id = "021edb24-77b6-40d7-844d-9069e046a7e5",
                    name = "photo.png",
                    size = 123,
                    mimeType = "image/png",
                ),
            ),
            files,
        )
    }

    @Test
    fun stripsUnsafeFilenamePath() {
        val files = parseOutbox(
            """[{"id":"021edb24-77b6-40d7-844d-9069e046a7e5","name":"../photo.png","size":1,"mimeType":"image/png"}]""",
        )
        assertEquals("photo.png", files.single().name)
    }

    @Test
    fun rejectsInvalidIdentifier() {
        assertThrows(IllegalArgumentException::class.java) {
            parseOutbox(
                """[{"id":"../bad","name":"photo.png","size":1,"mimeType":"image/png"}]""",
            )
        }
    }

    @Test
    fun rejectsNegativeSize() {
        assertThrows(IllegalArgumentException::class.java) {
            parseOutbox(
                """[{"id":"021edb24-77b6-40d7-844d-9069e046a7e5","name":"photo.png","size":-1,"mimeType":"image/png"}]""",
            )
        }
    }
}
