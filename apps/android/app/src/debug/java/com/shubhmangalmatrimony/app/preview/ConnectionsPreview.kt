package com.shubhmangalmatrimony.app.preview

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.unit.dp
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*
import java.util.Date

internal enum class PreviewDelivery(@param:StringRes val label: Int) {
    Pending(R.string.member_message_pending),
    Sent(R.string.connections_local_sent),
    Failed(R.string.member_message_failed),
}

internal data class PreviewMessage(
    val body: String,
    val sentAt: Long,
    val delivery: PreviewDelivery = PreviewDelivery.Sent,
)

private enum class InboxView(@param:StringRes val label: Int) {
    Received(R.string.connections_received),
    Sent(R.string.connections_sent),
    Accepted(R.string.connections_accepted),
}

@Composable
internal fun InterestsPreview(
    accepted: Boolean,
    declined: Boolean,
    blocked: Boolean,
    sent: List<String>,
    onOpen: () -> Unit,
    onWithdraw: (SampleProfile) -> Unit,
) {
    var view by rememberSaveable { mutableStateOf(InboxView.Received) }
    ScreenColumn {
        MemberTitle(stringResource(R.string.preview_interests))
        SecondaryScrollableTabRow(view.ordinal, divider = {}, edgePadding = Spacing.XSmall) {
            InboxView.entries.forEach { section ->
                Tab(
                    selected = view == section,
                    onClick = { view = section },
                    text = { Text(stringResource(section.label)) },
                )
            }
        }
        val hasExample = !blocked && when (view) {
            InboxView.Received -> !accepted && !declined
            InboxView.Sent -> false
            InboxView.Accepted -> accepted
        }
        if (view == InboxView.Sent && sent.isNotEmpty()) {
            SampleProfile.entries.filter { it.name in sent }.forEach { profile ->
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.Small)) {
                    SampleMemberAvatar(profile)
                    Column(Modifier.weight(1f)) {
                        Text(stringResource(profile.displayName), style = MaterialTheme.typography.titleMedium)
                        Text(stringResource(R.string.member_interest_sent), style = MaterialTheme.typography.bodySmall)
                    }
                    TextButton({ onWithdraw(profile) }) { Text(stringResource(R.string.member_withdraw)) }
                }
            }
        } else if (hasExample) {
            SettingsRow(
                stringResource(R.string.sample_anagha),
                BrandIcon.Profile,
                stringResource(if (accepted) R.string.connections_connected else R.string.connections_sample_interest),
                onClick = onOpen,
            )
        } else {
            IconTile(BrandIcon.Heart)
            StatusPanel(stringResource(R.string.preview_interests_empty), stringResource(R.string.connections_empty_body))
        }
    }
}

@Composable
internal fun InterestDetail(accepted: Boolean, blocked: Boolean, onAccept: () -> Unit, onDecline: () -> Unit, onBack: () -> Unit) {
    ScreenColumn {
        ScreenBack(onBack)
        if (blocked) IconTile(BrandIcon.Shield) else SampleMemberAvatar(SampleProfile.Anagha)
        ScreenHeading(stringResource(R.string.sample_anagha))
        if (blocked) {
            StatusPanel(stringResource(R.string.connections_blocked), stringResource(R.string.connections_blocked_body))
            return@ScreenColumn
        }
        Text(stringResource(if (accepted) R.string.connections_connected else R.string.connections_sample_interest))
        if (accepted) {
            Text(stringResource(R.string.connections_connected_body), color = MaterialTheme.colorScheme.onSurfaceVariant)
        } else {
            PrimaryAction(stringResource(R.string.connections_accept), onAccept, Modifier.fillMaxWidth())
            TextButton(onDecline) { Text(stringResource(R.string.member_decline)) }
        }
    }
}

@Composable
internal fun ChatInbox(available: Boolean, latest: PreviewMessage?, onOpen: () -> Unit) {
    ScreenColumn {
        MemberTitle(stringResource(R.string.preview_chats))
        if (available) {
            SettingsRow(
                stringResource(R.string.sample_anagha), BrandIcon.Chat,
                latest?.body ?: stringResource(R.string.connections_sample_message), onClick = onOpen,
            )
        } else {
            IconTile(BrandIcon.Chat)
            StatusPanel(stringResource(R.string.preview_chats_empty), stringResource(R.string.preview_chats_body))
        }
    }
}

@Composable
internal fun ConversationPreview(
    blocked: Boolean,
    messages: List<PreviewMessage>,
    onSend: (String) -> Unit,
    onBack: () -> Unit,
    onInfo: () -> Unit,
    onRetry: ((Int) -> Unit)? = null,
) {
    var draft by remember { mutableStateOf("") }
    val keyboard = LocalSoftwareKeyboardController.current
    val context = LocalContext.current
    val listState = rememberLazyListState()
    LaunchedEffect(messages.size) {
        if (messages.isNotEmpty() && !blocked) listState.scrollToItem(messages.size)
    }

    Box(Modifier.fillMaxSize().safeDrawingPadding().imePadding(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.widthIn(max = Dimensions.ContentWidth).fillMaxSize().padding(horizontal = Spacing.Medium)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.XSmall)) {
                ScreenBack(onBack)
                if (blocked) IconTile(BrandIcon.Shield) else SampleMemberAvatar(SampleProfile.Anagha)
                Text(stringResource(R.string.sample_anagha), Modifier.weight(1f), style = MaterialTheme.typography.titleMedium)
                GlyphButton(BrandIcon.More, stringResource(R.string.connections_info), onInfo)
            }
            HorizontalDivider(Modifier.padding(top = Spacing.Small))
            if (blocked) {
                StatusPanel(
                    stringResource(R.string.connections_blocked),
                    stringResource(R.string.connections_blocked_body),
                    modifier = Modifier.padding(vertical = Spacing.Medium),
                )
            } else {
                LazyColumn(
                    state = listState,
                    modifier = Modifier.weight(1f).fillMaxWidth(),
                    contentPadding = PaddingValues(vertical = Spacing.Medium),
                    verticalArrangement = Arrangement.spacedBy(Spacing.Small),
                ) {
                    item {
                        Surface(color = MaterialTheme.colorScheme.surfaceContainerHigh, shape = MaterialTheme.shapes.medium) {
                            Text(stringResource(R.string.connections_sample_message), Modifier.padding(Spacing.Small))
                        }
                    }
                    itemsIndexed(messages) { index, message ->
                        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.End) {
                            Surface(
                                color = MaterialTheme.colorScheme.secondaryContainer,
                                shape = MaterialTheme.shapes.medium,
                            ) {
                                Column(Modifier.padding(Spacing.Small)) {
                                    Text(message.body, color = MaterialTheme.colorScheme.onSecondaryContainer)
                                    Text(
                                        stringResource(R.string.member_message_status,
                                            android.text.format.DateFormat.getTimeFormat(context).format(Date(message.sentAt)),
                                            stringResource(message.delivery.label)),
                                        style = MaterialTheme.typography.labelSmall,
                                        color = MaterialTheme.colorScheme.onSecondaryContainer,
                                    )
                                    if (message.delivery == PreviewDelivery.Failed && onRetry != null) {
                                        TextButton({ onRetry(index) }, Modifier.heightIn(min = Dimensions.TouchTarget)) {
                                            Text(stringResource(R.string.member_message_retry))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                Row(Modifier.padding(bottom = Spacing.Small), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.XSmall)) {
                    FormField(stringResource(R.string.connections_message_label), draft,
                        { draft = it.take(500) }, modifier = Modifier.weight(1f).heightIn(max = 112.dp), singleLine = false)
                    FilledIconButton(
                        onClick = { onSend(draft.trim()); draft = ""; keyboard?.hide() },
                        modifier = Modifier.size(Dimensions.TouchTarget), enabled = draft.isNotBlank(),
                        colors = IconButtonDefaults.filledIconButtonColors(
                            containerColor = androidx.compose.ui.res.colorResource(R.color.brand_burgundy),
                            contentColor = androidx.compose.ui.graphics.Color.White,
                        ),
                    ) { BrandGlyph(BrandIcon.Send, Modifier.size(21.dp), stringResource(R.string.connections_send)) }
                }
            }
        }
    }
}

@Composable
internal fun ConversationInfo(
    profile: SampleProfile,
    blocked: Boolean,
    contactPending: Boolean,
    onContactRequest: (() -> Unit)?,
    onBlock: () -> Unit,
    onBack: () -> Unit,
) {
    var confirm by rememberSaveable { mutableStateOf(false) }
    var report by rememberSaveable { mutableStateOf(false) }
    var reportRecorded by rememberSaveable { mutableStateOf(false) }
    ScreenColumn {
        ScreenBack(onBack)
        IconTile(BrandIcon.Shield)
        ScreenHeading(stringResource(if (onContactRequest == null) R.string.safety_title else R.string.connections_info))
        Text(stringResource(profile.displayName), style = MaterialTheme.typography.titleLarge)
        HorizontalDivider()
        if (onContactRequest != null) {
            Text(stringResource(R.string.connections_contact_body), color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        if (blocked) {
            Text(stringResource(R.string.connections_blocked))
        } else {
            if (contactPending) {
                Text(stringResource(R.string.connections_contact_pending))
            } else if (onContactRequest != null) {
                SettingsRow(stringResource(R.string.connections_request_contact), BrandIcon.Lock, onClick = onContactRequest)
            }
            SettingsRow(stringResource(R.string.connections_block), BrandIcon.Shield) { confirm = true }
        }
        SettingsRow(stringResource(R.string.connections_report), BrandIcon.Help) { report = true }
        if (reportRecorded) Text(stringResource(R.string.connections_report_recorded))
    }
    if (confirm) ConfirmDialog(
        stringResource(R.string.connections_block), stringResource(R.string.connections_block_confirm),
        stringResource(R.string.connections_block),
        onDismiss = { confirm = false },
        onConfirm = {
            confirm = false
            onBlock()
        },
    )
    if (report) ActionSheet(stringResource(R.string.connections_report), { report = false }) {
        Text(stringResource(R.string.connections_report_body))
        listOf(R.string.connections_report_message, R.string.connections_report_identity).forEach { reason ->
            SecondaryAction(stringResource(reason), {
                reportRecorded = true
                report = false
            })
        }
    }
}
