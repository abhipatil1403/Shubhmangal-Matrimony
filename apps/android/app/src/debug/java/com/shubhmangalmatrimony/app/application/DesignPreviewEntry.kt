package com.shubhmangalmatrimony.app.application

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.material3.Surface
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*
import com.shubhmangalmatrimony.app.core.settings.ThemeMode
import com.shubhmangalmatrimony.app.preview.ScreenPreviewEntry

@Composable
internal fun DesignPreviewEntry(theme: ThemeMode, onThemeSelected: (ThemeMode) -> Unit) {
    var open by rememberSaveable { mutableStateOf(false) }
    SecondaryAction(stringResource(R.string.gallery_title), { open = true })
    if (open) {
        Dialog(onDismissRequest = { open = false }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            Surface { Gallery { open = false } }
        }
    }
    ScreenPreviewEntry(theme, onThemeSelected)
}

@Composable
private fun Gallery(onBack: () -> Unit) {
    var name by rememberSaveable { mutableStateOf("") }
    var showError by rememberSaveable { mutableStateOf(false) }
    var sheet by rememberSaveable { mutableStateOf(false) }
    var confirm by rememberSaveable { mutableStateOf(false) }

    ScreenColumn(title = stringResource(R.string.gallery_title)) {
        ScreenBack(onBack)
        FormField(
            label = stringResource(R.string.gallery_name),
            value = name,
            onValueChange = { name = it },
            errorText = if (showError && name.isBlank()) stringResource(R.string.gallery_required) else null,
        )
        PrimaryAction(stringResource(R.string.gallery_check), { showError = true }, Modifier.fillMaxWidth())
        SecondaryAction(stringResource(R.string.gallery_confirmation), { confirm = true })
        ProfileSummary(
            stringResource(R.string.gallery_sample_profile),
            stringResource(R.string.gallery_sample_details),
            onOpen = { sheet = true },
        )
        HorizontalDivider()
        StatusPanel(stringResource(R.string.ui_loading), stringResource(R.string.gallery_loading), loading = true)
        StatusPanel(stringResource(R.string.gallery_empty), stringResource(R.string.gallery_empty_detail))
        StatusPanel(stringResource(R.string.gallery_offline), stringResource(R.string.gallery_offline_detail))
        StatusPanel(
            stringResource(R.string.gallery_error),
            stringResource(R.string.gallery_error_detail),
            actionLabel = stringResource(R.string.gallery_confirmation),
            onAction = { confirm = true },
        )
    }
    if (sheet) ActionSheet(stringResource(R.string.gallery_sample_profile), { sheet = false }) {
        Text(stringResource(R.string.gallery_sample_details))
        SecondaryAction(stringResource(R.string.done), { sheet = false })
    }
    if (confirm) ConfirmDialog(
        stringResource(R.string.gallery_confirmation),
        stringResource(R.string.gallery_confirmation_detail),
        stringResource(R.string.done),
        onDismiss = { confirm = false },
        onConfirm = { confirm = false },
    )
}
