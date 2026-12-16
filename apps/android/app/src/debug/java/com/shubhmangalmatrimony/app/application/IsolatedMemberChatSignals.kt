package com.shubhmangalmatrimony.app.application

import com.shubhmangalmatrimony.app.feature.member.ChatSignalTransportFailure
import com.shubhmangalmatrimony.app.feature.member.MemberChatSignals
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import okhttp3.HttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONObject
import java.io.IOException
import java.net.Proxy
import java.util.UUID
import java.util.concurrent.TimeUnit

internal class IsolatedMemberChatSignals(anonKey: String) : MemberChatSignals {
    private val endpoint = HttpUrl.Builder().scheme("http").host("127.0.0.1").port(55491)
        .addPathSegments("socket/websocket").addQueryParameter("vsn", "1.0.0")
        .addQueryParameter("apikey", anonKey).build()
    private val client = OkHttpClient.Builder().proxy(Proxy.NO_PROXY)
        .followRedirects(false).followSslRedirects(false).connectTimeout(8, TimeUnit.SECONDS)
        .pingInterval(30, TimeUnit.SECONDS).build()

    override fun events(account: UUID, accessToken: String) = callbackFlow {
        val topic = "realtime:member-chat:$account"
        val join = JSONObject().put("config", JSONObject().put("private", true)
            .put("broadcast", JSONObject().put("ack", false).put("self", false))
            .put("presence", JSONObject().put("enabled", false)))
            .put("access_token", accessToken)
        val request = Request.Builder().url(endpoint).header("Host", "realtime-dev.fixture.local").build()
        val socket = client.newWebSocket(request, object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                if (!webSocket.send(frame(topic, "phx_join", join, "1"))) close(ChatSignalTransportFailure())
            }

            override fun onMessage(webSocket: WebSocket, text: String) {
                if (text.length > 2_048) return
                val message = runCatching { JSONObject(text) }.getOrNull() ?: return
                if (message.optString("topic") != topic) return
                val payload = message.optJSONObject("payload") ?: return
                when (message.optString("event")) {
                    "phx_reply" -> if (message.optString("ref") == "1") {
                        if (payload.optString("status") == "ok") trySend(Unit)
                        else close(IOException("Private message signals are unavailable"))
                    }
                    "broadcast" -> if (payload.optString("event") == "messages_changed") trySend(Unit)
                    "phx_error", "phx_close" -> close(ChatSignalTransportFailure())
                }
            }

            override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
                webSocket.close(code, null)
                close(ChatSignalTransportFailure())
            }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                val denied = response?.code in setOf(401, 403)
                response?.body?.close()
                close(if (denied) IOException("Private message signals are unavailable") else ChatSignalTransportFailure())
            }
        })
        val heartbeat = launch {
            var reference = 2
            while (isActive) {
                delay(20_000)
                if (!socket.send(frame("phoenix", "heartbeat", JSONObject(), (reference++).toString()))) {
                    close(ChatSignalTransportFailure())
                    break
                }
            }
        }
        awaitClose {
            heartbeat.cancel()
            socket.cancel()
        }
    }

    private fun frame(topic: String, event: String, payload: JSONObject, ref: String) = JSONObject()
        .put("topic", topic).put("event", event).put("payload", payload).put("ref", ref).toString()
}
