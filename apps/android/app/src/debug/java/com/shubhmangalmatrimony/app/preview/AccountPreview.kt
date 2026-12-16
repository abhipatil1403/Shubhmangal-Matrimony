package com.shubhmangalmatrimony.app.preview

import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*

@Composable
internal fun AccountPreview(
    onSetup: () -> Unit,
    onShortlist: () -> Unit,
    onAppearance: () -> Unit,
    onLanguage: () -> Unit,
    onSafety: () -> Unit,
) {
    ScreenColumn {
        MemberTitle(stringResource(R.string.preview_profile))
        Surface(Modifier.fillMaxWidth(), color = MaterialTheme.colorScheme.surfaceContainerLow, shape = MaterialTheme.shapes.medium) {
            Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(Spacing.Small)) {
                IconTile(BrandIcon.Profile)
                Text(stringResource(R.string.account_profile_draft), style = MaterialTheme.typography.titleLarge)
                Text(stringResource(R.string.account_profile_draft_body), color = MaterialTheme.colorScheme.onSurfaceVariant)
                PrimaryAction(stringResource(R.string.onboarding_open), onSetup, icon = BrandIcon.Forward)
            }
        }
        SettingsRow(stringResource(R.string.discovery_shortlisted), BrandIcon.Bookmark, onClick = onShortlist)
        HorizontalDivider()
        Text(stringResource(R.string.profile_app_settings), style = MaterialTheme.typography.titleLarge)
        Column {
            SettingsRow(stringResource(R.string.appearance), BrandIcon.Appearance, onClick = onAppearance)
            SettingsRow(stringResource(R.string.preview_language), BrandIcon.Language, onClick = onLanguage)
        }
        HorizontalDivider()
        SettingsRow(stringResource(R.string.safety_title), BrandIcon.Shield, onClick = onSafety)
    }
}
