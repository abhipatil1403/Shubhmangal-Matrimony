package com.shubhmangalmatrimony.app.feature.member

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.BrandIcon
import com.shubhmangalmatrimony.app.core.design.PrimaryAction
import com.shubhmangalmatrimony.app.core.design.ScreenHeading
import com.shubhmangalmatrimony.app.core.design.SettingsRow
import com.shubhmangalmatrimony.app.data.auth.MemberPhoto

@Composable
internal fun PhotoSetup(state: MemberUiState, model: MemberViewModel) {
    val resolver = LocalContext.current.contentResolver
    var removing by remember { mutableStateOf<MemberPhoto?>(null) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        uri?.let { model.selectPhoto(resolver, it) }
    }
    ScreenHeading(stringResource(R.string.member_photos))
    Text(stringResource(R.string.member_photo_scope), color = MaterialTheme.colorScheme.onSurfaceVariant)
    if (state.photos.isEmpty()) Text(stringResource(R.string.member_photo_empty))
    state.photos.forEach { photo ->
        val title = if (photo.slot == 0) stringResource(R.string.member_photo_primary)
            else stringResource(R.string.member_photo_position, photo.slot + 1)
        val status = stringResource(when (photo.status) {
            "reserved" -> R.string.member_photo_reserved
            "processing" -> R.string.member_photo_processing
            "pending" -> R.string.member_photo_pending
            "approved" -> R.string.member_photo_approved
            else -> R.string.member_photo_rejected
        })
        if (photo.downloadPath == null) {
            Text(title, style = MaterialTheme.typography.titleMedium)
            Text(status, color = MaterialTheme.colorScheme.onSurfaceVariant)
        } else {
            SettingsRow(title, BrandIcon.Photo, status) { model.viewPhoto(photo) }
        }
        TextButton({ removing = photo }, enabled = !state.busy) { Text(stringResource(R.string.member_photo_remove)) }
        HorizontalDivider()
    }
    if (state.canRetryUpload) {
        PrimaryAction(stringResource(R.string.member_photo_retry), model::retryPhoto, Modifier.fillMaxWidth(), loading = state.busy)
    } else if (state.photos.size < 6) {
        PrimaryAction(stringResource(R.string.member_photo_add), {
            picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
        }, Modifier.fillMaxWidth(), loading = state.busy, icon = BrandIcon.Add)
    }
    TextButton(model::reloadPhotos, enabled = !state.busy) { Text(stringResource(R.string.member_photo_refresh)) }

    removing?.let { photo ->
        AlertDialog(
            onDismissRequest = { removing = null },
            title = { Text(stringResource(R.string.member_photo_remove)) },
            text = { Text(stringResource(R.string.member_photo_remove_detail)) },
            confirmButton = {
                TextButton({
                    removing = null
                    model.removePhoto(photo)
                }) { Text(stringResource(R.string.member_photo_remove)) }
            },
            dismissButton = { TextButton({ removing = null }) { Text(stringResource(android.R.string.cancel)) } },
        )
    }
    state.photoPreview?.let { image ->
        AlertDialog(
            onDismissRequest = model::closePhotoPreview,
            title = { Text(stringResource(R.string.member_photo_preview)) },
            text = {
                Image(image.asImageBitmap(), stringResource(R.string.member_photo_preview),
                    Modifier.fillMaxWidth().heightIn(max = 360.dp), contentScale = ContentScale.Fit)
            },
            confirmButton = { TextButton(model::closePhotoPreview) { Text(stringResource(R.string.member_photo_close)) } },
        )
    }
}
