package com.shubhmangalmatrimony.app.data.auth

import org.json.JSONObject
import java.time.Instant
import java.util.UUID

internal class MemberConnection(json: JSONObject) {
    val id: UUID = UUID.fromString(json.getString("connection_id"))
    val profileName: String = json.getString("display_name")
    val conversationId: UUID? = if (json.isNull("conversation_id")) null else UUID.fromString(json.getString("conversation_id"))
}

internal class MemberMessage(json: JSONObject) {
    val id: UUID = UUID.fromString(json.getString("message_id"))
    val sent: Boolean = json.getString("direction") == "sent"
    val body: String = json.getString("body")
    val createdAt: Instant = Instant.parse(json.getString("created_at"))
}

internal class MessageCursor(json: JSONObject) {
    val messageId: UUID = UUID.fromString(json.getString("message_id"))
    val createdAt: Instant = Instant.parse(json.getString("created_at"))
}

internal class MessagePage(json: JSONObject) {
    val messages: List<MemberMessage> = json.getJSONArray("messages").let { rows ->
        List(rows.length()) { MemberMessage(rows.getJSONObject(it)) }
    }
    val cursor: MessageCursor? = if (json.isNull("next_cursor")) null else MessageCursor(json.getJSONObject("next_cursor"))
}
