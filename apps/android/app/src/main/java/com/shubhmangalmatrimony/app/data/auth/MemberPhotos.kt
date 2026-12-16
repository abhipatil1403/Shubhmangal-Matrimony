package com.shubhmangalmatrimony.app.data.auth

import org.json.JSONObject
import java.io.IOException
import java.util.UUID

internal class MemberPhoto(json: JSONObject) {
    val id: UUID = UUID.fromString(json.getString("photo_id"))
    val slot: Int = json.getInt("slot")
    val status: String = json.getString("status")
    val downloadPath: String? = if (json.isNull("download_path")) null else json.getString("download_path")

    init {
        if (slot !in 0..5 || downloadPath != null && downloadPath != photoPath(id, true)) {
            throw IOException("Invalid private photo response")
        }
    }
}

internal class MemberPhotoReservation(json: JSONObject) {
    val id: UUID = UUID.fromString(json.getString("photo_id"))
    val uploadPath: String = json.getString("upload_path")

    init {
        if (json.getString("bucket") != PROFILE_MEDIA_BUCKET || uploadPath != photoPath(id, false)) {
            throw IOException("Invalid private photo reservation")
        }
    }
}

internal const val PROFILE_MEDIA_BUCKET = "profile-media"

private fun photoPath(id: UUID, normalized: Boolean) =
    "member-photo/$id/${if (normalized) "normalized.jpg" else "incoming.jpg"}"
