package org.example.openshepherd

internal typealias Fields = Map<String, Any>

// An endpoint can have one saved login. Its secret is released only for
// the exact fingerprint and auth method that were originally saved.
internal class Logins(private val entries: MutableList<Fields>) {
    private val visible = setOf("host", "port", "user", "pin", "usesKey")

    fun perform(action: String, input: Fields): Any {
        if (action == "list") return entries.map { row -> row.filterKeys { it in visible } }
        val host = input["host"] as String
        val port = input["port"] as Int
        val user = input["user"] as String
        val pin = input["pin"] as String
        val usesKey = input["usesKey"] as Boolean
        require(host.isNotBlank() && user.isNotBlank() && pin.isNotBlank() && port in 1..65535)
        val current = entries.firstOrNull {
            host.equals(it["host"] as String, ignoreCase = true) &&
                port == it["port"] && user == it["user"]
        }
        when (action) {
            "save" -> {
                val secret = input["secret"] as String
                val key = input["keyText"] as String?
                require(secret.toByteArray().size <= 65536 && usesKey == (key != null))
                if (key != null) require(key.toByteArray().size in 1..65536)
                else require(secret.isNotEmpty())
                if (current != null) entries.remove(current)
                entries.add(0, input.filterKeys { it in visible || it == "secret" || it == "keyText" })
            }
            "unlock", "forget" -> {
                require(current != null && current["pin"] == pin && current["usesKey"] == usesKey)
                if (action == "unlock") return current
                entries.remove(current)
            }
            else -> error("Unknown login action")
        }
        return true
    }
}
