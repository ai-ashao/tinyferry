package io.github.aiashao.tinyferry

import android.content.Context
import org.json.JSONObject

data class PairedReceiver(
    val version: Int,
    val name: String,
    val host: String,
    val port: Int,
    val token: String,
) {
    val baseUrl: String get() = "http://$host:$port"

    companion object {
        fun parse(value: String): PairedReceiver {
            val json = JSONObject(value)
            val receiver = PairedReceiver(
                version = json.getInt("version"),
                name = json.getString("name").trim(),
                host = json.getString("host").trim(),
                port = json.getInt("port"),
                token = json.getString("token").trim(),
            )
            require(receiver.version == 1) { "不支持该配对版本" }
            require(receiver.name.isNotEmpty()) { "缺少接收端名称" }
            require(receiver.host.matches(Regex("^[A-Za-z0-9.:-]+$"))) { "接收端地址无效" }
            require(receiver.port in 1..65_535) { "接收端端口无效" }
            require(receiver.token.length >= 32) { "配对令牌无效" }
            return receiver
        }
    }
}

class PairingStore(context: Context) {
    private val preferences = context.getSharedPreferences("pairing", Context.MODE_PRIVATE)

    fun load(): PairedReceiver? {
        val raw = preferences.getString(KEY, null) ?: return null
        return runCatching { PairedReceiver.parse(raw) }.getOrNull()
    }

    fun save(receiver: PairedReceiver) {
        val raw = JSONObject()
            .put("version", receiver.version)
            .put("name", receiver.name)
            .put("host", receiver.host)
            .put("port", receiver.port)
            .put("token", receiver.token)
            .toString()
        preferences.edit().putString(KEY, raw).apply()
    }

    fun clear() {
        preferences.edit().remove(KEY).apply()
    }

    private companion object {
        const val KEY = "receiver"
    }
}
