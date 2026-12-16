package com.shubhmangalmatrimony.app.data.auth

import org.json.JSONObject
import java.util.UUID

internal class MemberInterest(json: JSONObject) {
    val id: UUID = UUID.fromString(json.getString("interest_id"))
    val direction: String = json.getString("direction")
    val profileId: UUID = UUID.fromString(json.getString("profile_id"))
    val profileName: String = json.getString("display_name")
    val status: String = json.getString("status")
}
