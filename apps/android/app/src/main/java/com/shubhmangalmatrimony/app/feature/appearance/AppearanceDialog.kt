package com.shubhmangalmatrimony.app.feature.appearance

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import com.shubhmangalmatrimony.app.core.design.Dimensions
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.Spacing
import com.shubhmangalmatrimony.app.core.settings.ThemeMode

@Composable
internal fun AppearanceDialog(
    theme: ThemeMode,
    onThemeSelected: (ThemeMode) -> Unit,
    onDismiss: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.appearance)) },
        text = {
            Column(Modifier.selectableGroup().verticalScroll(rememberScrollState())) {
                ThemeMode.entries.forEach { mode ->
                    val label = when (mode) {
                        ThemeMode.System -> R.string.theme_system
                        ThemeMode.Light -> R.string.theme_light
                        ThemeMode.Dark -> R.string.theme_dark
                    }
                    val selected = mode == theme
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = Dimensions.TouchTarget)
                            .selectable(selected, role = Role.RadioButton) { onThemeSelected(mode) },
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        RadioButton(selected = selected, onClick = null)
                        Text(stringResource(label), modifier = Modifier.padding(start = Spacing.Small))
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss, modifier = Modifier.heightIn(min = Dimensions.TouchTarget)) {
                Text(stringResource(R.string.done))
            }
        },
    )
}
