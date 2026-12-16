package com.shubhmangalmatrimony.app.feature.member

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.BrandIcon
import com.shubhmangalmatrimony.app.core.design.FormField
import com.shubhmangalmatrimony.app.core.design.GlyphButton
import com.shubhmangalmatrimony.app.core.design.ScreenHeading
import com.shubhmangalmatrimony.app.core.design.SettingsRow
import com.shubhmangalmatrimony.app.core.design.StatusPanel
import com.shubhmangalmatrimony.app.data.auth.MemberMessage
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@Composable
internal fun Connections(state: MemberUiState, model: MemberViewModel) {
    ScreenHeading(stringResource(R.string.member_connections))
    if (state.connections.isEmpty()) {
        StatusPanel(stringResource(R.string.member_connections_empty), stringResource(R.string.member_connections_empty_detail))
    }
    state.connections.forEach { connection ->
        SettingsRow(connection.profileName, BrandIcon.Chat, stringResource(
            if (connection.conversationId == null) R.string.member_conversation_start else R.string.member_conversation_open,
        )) { model.openConversation(connection) }
    }
    TextButton(model::openConnections, enabled = !state.busy) { Text(stringResource(R.string.member_connections_refresh)) }
    if (state.busy) LinearProgressIndicator(Modifier.fillMaxWidth())
}

@Composable
internal fun Conversation(state: MemberUiState, model: MemberViewModel) {
    var body by remember(state.conversationId) { mutableStateOf("") }
    val keyboard = LocalSoftwareKeyboardController.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(state.lastSentMessage) {
        if (state.lastSentMessage != null) body = ""
    }
    LaunchedEffect(state.conversationId, lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            model.watchMessageSignals().collect { model.onMessageSignal() }
        }
    }

    Column(Modifier.fillMaxSize().systemBarsPadding().imePadding()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            GlyphButton(BrandIcon.Back, stringResource(R.string.ui_back), model::openConnections, enabled = !state.busy)
            Text(state.contact?.profileName.orEmpty(), Modifier.weight(1f), style = MaterialTheme.typography.titleLarge)
            TextButton({ model.refreshMessages() }, enabled = !state.busy) { Text(stringResource(R.string.member_messages_refresh)) }
        }
        HorizontalDivider()
        state.message?.let {
            Text(stringResource(it), Modifier.padding(16.dp).semantics { liveRegion = LiveRegionMode.Polite })
        }
        if (state.busy) LinearProgressIndicator(Modifier.fillMaxWidth())

        if (state.messages.isEmpty()) {
            Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                Text(stringResource(R.string.member_conversation_empty), color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        } else {
            LazyColumn(Modifier.weight(1f).fillMaxWidth().padding(horizontal = 20.dp), reverseLayout = true,
                verticalArrangement = Arrangement.spacedBy(14.dp)) {
                items(state.messages, key = { it.id.toString() }) { message -> MessageLine(message) }
                if (state.messageCursor != null) {
                    item {
                        TextButton({ model.refreshMessages(older = true) }, enabled = !state.busy) {
                            Text(stringResource(R.string.member_messages_older))
                        }
                    }
                }
            }
        }

        HorizontalDivider()
        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            FormField(stringResource(R.string.member_message_body), body, {
                if (!state.busy && it.codePointCount(0, it.length) <= 4_000) body = it
            }, Modifier.weight(1f).heightIn(max = 120.dp), singleLine = false)
            GlyphButton(BrandIcon.Send, stringResource(R.string.member_message_send), {
                keyboard?.hide()
                model.sendMessage(body)
            }, enabled = body.isNotBlank() && !state.busy)
        }
    }
}

@Composable
private fun MessageLine(message: MemberMessage) {
    val formatter = DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(LocalConfiguration.current.locales[0])
    Box(Modifier.fillMaxWidth(), contentAlignment = if (message.sent) Alignment.CenterEnd else Alignment.CenterStart) {
        Column(Modifier.fillMaxWidth(0.84f)
            .background(if (message.sent) MaterialTheme.colorScheme.secondaryContainer else MaterialTheme.colorScheme.surfaceVariant,
                MaterialTheme.shapes.small)
            .padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(message.body, color = if (message.sent) MaterialTheme.colorScheme.onSecondaryContainer else MaterialTheme.colorScheme.onSurfaceVariant)
            Text(message.createdAt.atZone(ZoneId.systemDefault()).format(formatter), style = MaterialTheme.typography.labelSmall,
                color = if (message.sent) MaterialTheme.colorScheme.onSecondaryContainer else MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}
