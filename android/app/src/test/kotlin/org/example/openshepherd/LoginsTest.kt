package org.example.openshepherd

import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class LoginsTest {
    private val book = Logins(mutableListOf())
    private val identity = mapOf(
        "host" to "host.example", "port" to 22, "user" to "user",
        "pin" to "first", "usesKey" to false
    )
    private val login = identity + ("secret" to "example")

    @Test fun listDoesNotReleaseEitherCredential() {
        val key = identity + ("usesKey" to true)
        book.perform("save", key + mapOf("secret" to "passphrase", "keyText" to "example"))
        assertEquals(listOf(key), book.perform("list", emptyMap()))
    }

    @Test fun staleLoginCannotUnlockOrForget() {
        book.perform("save", login)
        for (change in listOf(
            "host" to "elsewhere.example", "port" to 2022, "pin" to "changed",
            "user" to "other", "usesKey" to true
        )) {
            for (action in listOf("unlock", "forget")) {
                assertThrows(IllegalArgumentException::class.java) {
                    book.perform(action, identity + change)
                }
            }
        }
        assertEquals(login, book.perform("unlock", identity))
        book.perform("forget", identity)
        assertEquals(emptyList<Fields>(), book.perform("list", emptyMap()))
    }

    @Test fun replacingALoginInvalidatesThePreviousFingerprint() {
        book.perform("save", login)
        val updated = login + mapOf("host" to "HOST.example", "pin" to "second")
        book.perform("save", updated)
        assertThrows(IllegalArgumentException::class.java) { book.perform("unlock", identity) }
        assertEquals(updated, book.perform("unlock", updated))
    }

    @Test fun rejectsInvalidOrUnboundedKeysAndEmptyPasswords() {
        for (change in listOf(
            "usesKey" to true, "secret" to "", "keyText" to "unexpected",
            "secret" to "a".repeat(65537), "pin" to "", "port" to 0
        )) {
            assertThrows(IllegalArgumentException::class.java) { book.perform("save", login + change) }
        }
        assertEquals(emptyList<Fields>(), book.perform("list", emptyMap()))
    }
}
