package com.shubhmangalmatrimony.app.preview

import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*

@Composable
internal fun SafetyCentre(onBack: () -> Unit, onBlocked: () -> Unit) {
    ScreenColumn {
        ScreenBack(onBack)
        IconTile(BrandIcon.Shield)
        ScreenHeading(stringResource(R.string.safety_title))
        Text(stringResource(R.string.safety_privacy), style = MaterialTheme.typography.titleLarge)
        Text(stringResource(R.string.safety_privacy_body))
        HorizontalDivider()
        Text(stringResource(R.string.safety_block_body), color = MaterialTheme.colorScheme.onSurfaceVariant)
        SettingsRow(stringResource(R.string.safety_blocked_profiles), BrandIcon.Lock, onClick = onBlocked)
    }
}

@Composable
internal fun BlockedProfiles(blocked: List<String>, onBack: () -> Unit) {
    ScreenColumn {
        ScreenBack(onBack)
        ScreenHeading(stringResource(R.string.safety_blocked_profiles))
        if (blocked.isNotEmpty()) {
            SampleProfile.entries.filter { it.name in blocked }.forEach { profile ->
                ProfileSummary(stringResource(profile.displayName), stringResource(R.string.connections_blocked))
            }
        } else {
            IconTile(BrandIcon.Shield)
            StatusPanel(stringResource(R.string.safety_empty), stringResource(R.string.safety_empty_body))
        }
    }
}
