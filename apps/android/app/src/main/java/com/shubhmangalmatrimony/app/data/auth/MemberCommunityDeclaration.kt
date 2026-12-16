package com.shubhmangalmatrimony.app.data.auth

import org.json.JSONObject

internal class MemberCommunityDeclaration(json: JSONObject) {
    val version: Int = json.getInt("declaration_version")
    val declared: Boolean = json.getBoolean("declared")
}
