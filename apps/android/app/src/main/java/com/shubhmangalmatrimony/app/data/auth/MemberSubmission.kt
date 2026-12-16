package com.shubhmangalmatrimony.app.data.auth

import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

internal data class OnboardingOption(val id: UUID, val name: String, val location: String? = null)

internal data class OnboardingCatalog(val languages: List<OnboardingOption>, val cities: List<OnboardingOption>) {
    constructor(json: JSONObject) : this(
        json.getJSONArray("languages").objects { OnboardingOption(uuid("id"), getString("name")) },
        json.getJSONArray("cities").objects {
            OnboardingOption(uuid("id"), getString("name"), "${getString("district")}, ${getString("state")}")
        },
    )
}

internal data class OnboardingBasics(
    val gender: String?,
    val maritalStatus: String?,
    val language: OnboardingOption?,
    val city: OnboardingOption?,
    val height: Int?,
) {
    constructor(json: JSONObject) : this(
        json.stringOrNull("gender"), json.stringOrNull("marital_status"),
        json.option("mother_tongue"), json.option("city"),
        if (json.isNull("height_cm")) null else json.getInt("height_cm"),
    )

    fun request() = JSONObject()
        .put("p_gender", gender ?: JSONObject.NULL)
        .put("p_marital", maritalStatus ?: JSONObject.NULL)
        .put("p_language", language?.id?.toString() ?: JSONObject.NULL)
        .put("p_city", city?.id?.toString() ?: JSONObject.NULL)
        .put("p_height", height ?: JSONObject.NULL)
}

internal data class MemberPrivacy(
    val discoverable: Boolean,
    val photoVisibility: String,
    val incomeVisible: Boolean,
    val familyVisible: Boolean,
    val activityVisible: Boolean,
) {
    constructor(json: JSONObject) : this(
        json.getBoolean("discoverable"), json.getString("photo_visibility"), json.getBoolean("income_visible"),
        json.getBoolean("family_visible"), json.getBoolean("activity_visible"),
    )

    fun request() = JSONObject()
        .put("p_discoverable", discoverable)
        .put("p_photo_visibility", photoVisibility)
        .put("p_income_visible", incomeVisible)
        .put("p_family_visible", familyVisible)
        .put("p_activity_visible", activityVisible)
}

internal class MemberPolicy(json: JSONObject) {
    val id = json.uuid("policy_id")
    val type = json.getString("policy_type")
    val version = json.getString("version")
    val reference = json.getString("content_reference")
    val hash = json.getString("content_hash")
    val accepted = json.getBoolean("accepted")
}

internal class MemberSubmission(json: JSONObject) {
    val status = json.getString("profile_status")
    val version = json.getInt("profile_version")
    val basicsComplete = json.getBoolean("basics_complete")
    val policiesAvailable = json.getBoolean("policies_available")
    val basics = OnboardingBasics(json.getJSONObject("basics"))
    val privacy = MemberPrivacy(json.getJSONObject("privacy"))
    val policies = json.getJSONArray("policies").objects(::MemberPolicy)
}

internal class MemberReviewOutcome(json: JSONObject) {
    val profileId = json.uuid("profile_id")
    val status = json.getString("profile_status")
    val reason = json.stringOrNull("reason")
}

private fun JSONObject.uuid(key: String) = UUID.fromString(getString(key))

private fun JSONObject.stringOrNull(key: String) = if (isNull(key)) null else getString(key)

private fun JSONObject.option(key: String): OnboardingOption? =
    stringOrNull("${key}_id")?.let { OnboardingOption(UUID.fromString(it), getString("${key}_name")) }

private fun <T> JSONArray.objects(convert: JSONObject.() -> T) = List(length()) { getJSONObject(it).convert() }
