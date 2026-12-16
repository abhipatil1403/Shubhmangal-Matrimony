package com.shubhmangalmatrimony.app.data.auth

import org.json.JSONObject
import java.util.UUID

internal data class DiscoveryProfile(val id: UUID, val name: String, val age: Int, val city: String?)

internal class DiscoveryPage(json: JSONObject) {
    val profiles = json.getJSONArray("profiles").let { rows ->
        List(rows.length()) { position ->
            val item = rows.getJSONObject(position)
            DiscoveryProfile(UUID.fromString(item.getString("id")), item.getString("display_name"), item.getInt("age"),
                if (item.isNull("city_name")) null else item.getString("city_name"))
        }
    }
    val cursor: UUID? = if (json.isNull("next_cursor")) null else UUID.fromString(json.getString("next_cursor"))
}
