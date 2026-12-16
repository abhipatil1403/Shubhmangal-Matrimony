package com.shubhmangalmatrimony.app.feature.member

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.PrimaryAction
import com.shubhmangalmatrimony.app.core.design.ScreenHeading
import com.shubhmangalmatrimony.app.core.design.StatusPanel

@Composable
internal fun Interests(state: MemberUiState, model: MemberViewModel) {
    var received by remember { mutableStateOf(true) }
    ScreenHeading(stringResource(R.string.member_interests))
    Row(Modifier.fillMaxWidth().selectableGroup()) {
        listOf(true to R.string.member_interests_received, false to R.string.member_interests_sent).forEach { (receive, label) ->
            val selected = received == receive
            Column(Modifier.weight(1f).selectable(selected = selected, role = Role.Tab, onClick = { received = receive })) {
                Box(Modifier.fillMaxWidth().heightIn(min = 48.dp), contentAlignment = Alignment.Center) {
                    Text(stringResource(label), style = MaterialTheme.typography.titleMedium)
                }
                HorizontalDivider(color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant)
            }
        }
    }
    val direction = if (received) "received" else "sent"
    val interests = state.interests.filter { it.direction == direction }
    if (interests.isEmpty()) {
        StatusPanel(stringResource(if (received) R.string.member_interests_none_received else R.string.member_interests_none_sent), "")
    }
    interests.forEach { interest ->
        Text(interest.profileName, style = MaterialTheme.typography.titleLarge)
        Text(stringResource(when (interest.status) {
            "accepted" -> R.string.member_interest_accepted
            "declined" -> R.string.member_interest_declined
            "withdrawn" -> R.string.member_interest_withdrawn
            "expired" -> R.string.member_interest_expired
            else -> R.string.member_interest_pending
        }), color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (received && interest.status == "pending") {
            PrimaryAction(stringResource(R.string.member_interest_accept), { model.respondInterest(interest, true) },
                Modifier.fillMaxWidth(), enabled = !state.busy)
            TextButton({ model.respondInterest(interest, false) }, enabled = !state.busy) {
                Text(stringResource(R.string.member_interest_decline))
            }
        }
        HorizontalDivider()
    }
    TextButton(model::openInterests, enabled = !state.busy) { Text(stringResource(R.string.member_interests_reload)) }
}
