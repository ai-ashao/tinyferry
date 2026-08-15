package io.github.aiashao.tinyferry

import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class PairedReceiverTest {
    @Test
    fun parsesVersionOnePayload() {
        val receiver = PairedReceiver.parse(
            """{"version":1,"name":"My Mac","host":"192.168.1.20","port":53317,"token":"abcdefghijklmnopqrstuvwxyz123456"}""",
        )
        assertEquals("My Mac", receiver.name)
        assertEquals("http://192.168.1.20:53317", receiver.baseUrl)
    }

    @Test
    fun rejectsUnsupportedVersion() {
        assertThrows(IllegalArgumentException::class.java) {
            PairedReceiver.parse(
                """{"version":2,"name":"My Mac","host":"192.168.1.20","port":53317,"token":"abcdefghijklmnopqrstuvwxyz123456"}""",
            )
        }
    }
}

