package com.shubhmangalmatrimony.app.preview

import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.roundToInt

@Composable
internal fun DraftPhotoGrid(photos: List<Uri>, onPick: () -> Unit, onPrimary: (Int) -> Unit, onRemove: (Int) -> Unit) {
    val compact = LocalWindowInfo.current.containerSize.width < with(LocalDensity.current) { 400.dp.roundToPx() }
    val columns = if (compact) 2 else 3
    (0..photos.size.coerceAtMost(2)).chunked(columns).forEach { slots ->
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Spacing.Small)) {
            slots.forEach { index ->
                val uri = photos.getOrNull(index)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    if (uri == null && index == photos.size) {
                        Surface(onClick = onPick, modifier = Modifier.fillMaxWidth().aspectRatio(0.8f),
                            shape = MaterialTheme.shapes.medium, color = MaterialTheme.colorScheme.primaryContainer) {
                            Column(horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.Center, modifier = Modifier.padding(Spacing.XSmall)) {
                                BrandGlyph(BrandIcon.Add)
                                Text(stringResource(R.string.onboarding_pick_photo), style = MaterialTheme.typography.labelMedium)
                            }
                        }
                    } else if (uri != null) {
                        Surface(Modifier.fillMaxWidth().aspectRatio(0.8f), shape = MaterialTheme.shapes.medium,
                            color = MaterialTheme.colorScheme.surfaceContainerLow) {
                            LocalPhoto(uri)
                        }
                        if (index == 0) Text(stringResource(R.string.onboarding_primary_photo),
                            style = MaterialTheme.typography.labelMedium)
                        if (index > 0) TextButton({ onPrimary(index) }) { Text(stringResource(R.string.onboarding_set_primary)) }
                        TextButton({ onRemove(index) }) { Text(stringResource(R.string.onboarding_remove_photo)) }
                    }
                }
            }
            repeat(columns - slots.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

@Composable
private fun LocalPhoto(uri: Uri) {
    val resolver = LocalContext.current.contentResolver
    val bitmap by produceState<ImageBitmap?>(initialValue = null, uri) {
        value = if (Build.VERSION.SDK_INT >= 28) withContext(Dispatchers.IO) {
            try {
                ImageDecoder.decodeBitmap(ImageDecoder.createSource(resolver, uri)) { decoder, info, _ ->
                    val scale = (400f / maxOf(info.size.width, info.size.height)).coerceAtMost(1f)
                    decoder.setTargetSize(
                        (info.size.width * scale).roundToInt().coerceAtLeast(1),
                        (info.size.height * scale).roundToInt().coerceAtLeast(1),
                    )
                }.asImageBitmap()
            } catch (_: java.io.IOException) {
                null
            } catch (_: SecurityException) {
                null
            }
        } else null
    }
    val preview = bitmap
    if (preview != null) {
        Image(preview, stringResource(R.string.onboarding_photo_selected), Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
    } else {
        Box(contentAlignment = Alignment.Center) {
            BrandGlyph(BrandIcon.Photo, description = stringResource(R.string.onboarding_photo_selected))
        }
    }
}
