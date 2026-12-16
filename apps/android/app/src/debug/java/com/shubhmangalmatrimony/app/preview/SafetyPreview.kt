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
        ScreenHeading(stringResource(R.string.safety_title))
        Text(stringResource(R.string.safety_privacy), style = MaterialTheme.typography.titleLarge)
        Text(stringResource(R.string.safety_privacy_body))
        HorizontalDivider()
        Text(stringResource(R.string.safety_block_body), color = MaterialTheme.colorScheme.onSurfaceVariant)
        SecondaryAction(stringResource(R.string.safety_blocked_profiles), onBlocked)
    }
}

@Composable
internal fun BlockedProfiles(blocked: Boolean, onBack: () -> Unit) {
    ScreenColumn {
        ScreenBack(onBack)
        ScreenHeading(stringResource(R.string.safety_blocked_profiles))
        if (blocked) {
            ProfileSummary(stringResource(R.string.sample_anagha), stringResource(R.string.connections_blocked))
        } else {
            StatusPanel(stringResource(R.string.safety_empty), stringResource(R.string.safety_empty_body))
        }
    }
}
