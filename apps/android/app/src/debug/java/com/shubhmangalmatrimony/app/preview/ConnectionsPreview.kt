package com.shubhmangalmatrimony.app.preview

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*

private enum class InboxView(@param:StringRes val label: Int) {
    Received(R.string.connections_received),
    Sent(R.string.connections_sent),
    Accepted(R.string.connections_accepted),
}

@Composable
internal fun InterestsPreview(accepted: Boolean, blocked: Boolean, onClose: () -> Unit, onOpen: () -> Unit) {
    var view by rememberSaveable { mutableStateOf(InboxView.Received) }
    ScreenColumn {
        ScreenBack(onClose)
        ScreenHeading(stringResource(R.string.preview_interests))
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
            InboxView.Received -> !accepted
            InboxView.Sent -> false
            InboxView.Accepted -> accepted
        }
        if (hasExample) {
            ProfileSummary(
                stringResource(R.string.sample_anagha),
                stringResource(if (accepted) R.string.connections_connected else R.string.connections_sample_interest),
                onOpen = onOpen,
            )
        } else {
            StatusPanel(stringResource(R.string.preview_interests_empty), stringResource(R.string.connections_empty_body))
        }
    }
}

@Composable
internal fun InterestDetail(accepted: Boolean, blocked: Boolean, onAccept: () -> Unit, onBack: () -> Unit) {
    ScreenColumn {
        ScreenBack(onBack)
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
        }
    }
}

@Composable
internal fun ChatInbox(available: Boolean, onOpen: () -> Unit, onClose: () -> Unit) {
    ScreenColumn {
        ScreenBack(onClose)
        ScreenHeading(stringResource(R.string.preview_chats))
        if (available) {
            ProfileSummary(stringResource(R.string.sample_anagha), stringResource(R.string.connections_connected), onOpen = onOpen)
        } else {
            StatusPanel(stringResource(R.string.preview_chats_empty), stringResource(R.string.preview_chats_body))
        }
    }
}

@Composable
internal fun ConversationPreview(
    blocked: Boolean,
    messages: List<String>,
    onSend: (String) -> Unit,
    onBack: () -> Unit,
    onInfo: () -> Unit,
) {
    var draft by remember { mutableStateOf("") }
    val keyboard = LocalSoftwareKeyboardController.current
    val listState = rememberLazyListState()
    LaunchedEffect(messages.size) {
        if (messages.isNotEmpty() && !blocked) listState.scrollToItem(messages.size)
    }

    Box(Modifier.fillMaxSize().safeDrawingPadding().imePadding(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.widthIn(max = Dimensions.ContentWidth).fillMaxSize().padding(horizontal = Spacing.Medium)) {
            ScreenBack(onBack)
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                ScreenHeading(stringResource(R.string.sample_anagha), Modifier.weight(1f))
                TextButton(onInfo, Modifier.heightIn(min = Dimensions.TouchTarget)) {
                    Text(stringResource(R.string.connections_info))
                }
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
                        Text(
                            stringResource(R.string.connections_sample_message),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    items(messages) { message ->
                        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.End) {
                            Surface(
                                color = MaterialTheme.colorScheme.secondaryContainer,
                                shape = MaterialTheme.shapes.medium,
                            ) {
                                Column(Modifier.padding(Spacing.Small)) {
                                    Text(message, color = MaterialTheme.colorScheme.onSecondaryContainer)
                                    Text(
                                        stringResource(R.string.connections_local_sent),
                                        style = MaterialTheme.typography.labelSmall,
                                        color = MaterialTheme.colorScheme.onSecondaryContainer,
                                    )
                                }
                            }
                        }
                    }
                }
                FormField(
                    stringResource(R.string.connections_message_label), draft,
                    { draft = it.take(500) }, singleLine = false,
                )
                PrimaryAction(
                    stringResource(R.string.connections_send),
                    onClick = {
                        onSend(draft.trim())
                        draft = ""
                        keyboard?.hide()
                    },
                    modifier = Modifier.align(Alignment.End).padding(bottom = Spacing.Small),
                    enabled = draft.isNotBlank(),
                )
            }
        }
    }
}

@Composable
internal fun ConversationInfo(
    blocked: Boolean,
    contactPending: Boolean,
    onContactRequest: () -> Unit,
    onBlock: () -> Unit,
    onBack: () -> Unit,
) {
    var confirm by rememberSaveable { mutableStateOf(false) }
    var report by rememberSaveable { mutableStateOf(false) }
    var reportRecorded by rememberSaveable { mutableStateOf(false) }
    ScreenColumn {
        ScreenBack(onBack)
        ScreenHeading(stringResource(R.string.connections_info))
        Text(stringResource(R.string.sample_anagha), style = MaterialTheme.typography.titleLarge)
        HorizontalDivider()
        Text(stringResource(R.string.connections_contact_body), color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (blocked) {
            Text(stringResource(R.string.connections_blocked))
        } else {
            if (contactPending) {
                Text(stringResource(R.string.connections_contact_pending))
            } else {
                SecondaryAction(stringResource(R.string.connections_request_contact), onContactRequest)
            }
            SecondaryAction(stringResource(R.string.connections_block), { confirm = true })
        }
        SecondaryAction(stringResource(R.string.connections_report), { report = true })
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
