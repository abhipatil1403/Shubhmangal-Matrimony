package com.shubhmangalmatrimony.app.core.design

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.res.colorResource
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.error
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.shubhmangalmatrimony.app.R

@Composable
internal fun ScreenColumn(
    modifier: Modifier = Modifier,
    title: String? = null,
    centered: Boolean = false,
    content: @Composable ColumnScope.() -> Unit,
) {
    BoxWithConstraints(modifier.fillMaxSize().safeDrawingPadding(), contentAlignment = Alignment.TopCenter) {
        val viewportHeight = maxHeight
        Column(
            modifier = Modifier.widthIn(max = Dimensions.ContentWidth).fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .heightIn(min = if (centered) viewportHeight else 0.dp)
                .padding(horizontal = Spacing.Medium, vertical = 16.dp),
            verticalArrangement = Arrangement.spacedBy(
                18.dp, if (centered) Alignment.CenterVertically else Alignment.Top,
            ),
            horizontalAlignment = if (centered) Alignment.CenterHorizontally else Alignment.Start,
        ) {
            if (title != null) ScreenHeading(title)
            content()
        }
    }
}

@Composable
internal fun ScreenHeading(title: String, modifier: Modifier = Modifier) {
    Text(title, modifier.semantics { heading() }, style = MaterialTheme.typography.headlineLarge)
}

@Composable
internal fun PrimaryAction(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    loading: Boolean = false,
    icon: BrandIcon? = null,
) {
    Button(
        onClick,
        modifier.heightIn(min = 52.dp),
        enabled = enabled && !loading,
        shape = MaterialTheme.shapes.small,
        colors = ButtonDefaults.buttonColors(
            containerColor = colorResource(R.color.brand_burgundy),
            contentColor = Color.White,
        ),
    ) {
        if (loading) {
            CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp)
            Spacer(Modifier.width(Spacing.XSmall))
            Text(stringResource(R.string.ui_loading))
        } else {
            Text(label, textAlign = TextAlign.Center)
            if (icon != null) {
                Spacer(Modifier.width(Spacing.XSmall))
                BrandGlyph(icon, Modifier.size(18.dp))
            }
        }
    }
}

@Composable
internal fun SecondaryAction(label: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    OutlinedButton(
        onClick,
        modifier.heightIn(min = 52.dp),
        shape = MaterialTheme.shapes.small,
        border = BorderStroke(1.dp, MaterialTheme.colorScheme.primary.copy(alpha = 0.65f)),
        colors = ButtonDefaults.outlinedButtonColors(
            containerColor = MaterialTheme.colorScheme.surface.copy(alpha = 0.9f),
            contentColor = MaterialTheme.colorScheme.primary,
        ),
    ) { Text(label, textAlign = TextAlign.Center) }
}

@Composable
internal fun FormField(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    supportingText: String? = null,
    errorText: String? = null,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    visualTransformation: VisualTransformation = VisualTransformation.None,
    trailingIcon: (@Composable () -> Unit)? = null,
    leadingIcon: BrandIcon? = null,
    singleLine: Boolean = true,
    focusRequester: FocusRequester? = null,
) {
    val fieldModifier = if (focusRequester == null) modifier else modifier.focusRequester(focusRequester)
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        modifier = fieldModifier.fillMaxWidth().semantics { if (errorText != null) error(errorText) },
        label = { Text(label) },
        isError = errorText != null,
        supportingText = (errorText ?: supportingText)?.let { message -> { Text(message) } },
        keyboardOptions = keyboardOptions,
        visualTransformation = visualTransformation,
        trailingIcon = trailingIcon,
        leadingIcon = leadingIcon?.let { icon -> { BrandGlyph(icon, Modifier.size(20.dp)) } },
        shape = MaterialTheme.shapes.small,
        singleLine = singleLine,
    )
}

@Composable
internal fun StatusPanel(
    title: String,
    message: String,
    modifier: Modifier = Modifier,
    loading: Boolean = false,
    actionLabel: String? = null,
    onAction: () -> Unit = {},
) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(Spacing.Small)) {
        if (loading) LinearProgressIndicator(Modifier.fillMaxWidth())
        Text(title, Modifier.semantics { heading() }, style = MaterialTheme.typography.titleLarge)
        Text(message, color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (actionLabel != null) SecondaryAction(actionLabel, onAction)
    }
}

@Composable
internal fun ProfileSummary(
    name: String,
    details: String,
    modifier: Modifier = Modifier,
    onOpen: (() -> Unit)? = null,
) {
    val text: @Composable () -> Unit = {
        Column(Modifier.fillMaxWidth().padding(vertical = Spacing.Small)) {
            Text(name, style = MaterialTheme.typography.titleLarge)
            Text(details, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
    if (onOpen == null) {
        Surface(modifier.fillMaxWidth(), color = MaterialTheme.colorScheme.surface, content = text)
    } else {
        val haptic = LocalHapticFeedback.current
        Surface(
            onClick = {
                haptic.performHapticFeedback(HapticFeedbackType.VirtualKey)
                onOpen()
            },
            modifier = modifier.fillMaxWidth().heightIn(min = Dimensions.TouchTarget),
            shape = MaterialTheme.shapes.medium,
            color = MaterialTheme.colorScheme.surfaceContainerLow,
        ) {
            Box(Modifier.padding(horizontal = Spacing.Small)) { text() }
        }
    }
}

@Composable
internal fun ScreenBack(onBack: () -> Unit) {
    GlyphButton(BrandIcon.Back, stringResource(R.string.ui_back), onBack)
}

@Composable
internal fun GlyphButton(icon: BrandIcon, label: String, onClick: () -> Unit, enabled: Boolean = true) {
    IconButton(onClick, modifier = Modifier.size(Dimensions.TouchTarget), enabled = enabled) {
        BrandGlyph(icon, Modifier.size(22.dp), description = label)
    }
}

@Composable
internal fun UtilityAction(label: String, icon: BrandIcon, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Column(
        modifier.heightIn(min = Dimensions.TouchTarget).clickable(role = androidx.compose.ui.semantics.Role.Button, onClick = onClick)
            .padding(horizontal = 4.dp, vertical = 5.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
    ) {
        BrandGlyph(icon, Modifier.size(18.dp))
        Text(label, textAlign = TextAlign.Center, style = MaterialTheme.typography.labelSmall)
    }
}

@Composable
internal fun ConfirmDialog(title: String, message: String, action: String, onDismiss: () -> Unit, onConfirm: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = { Text(message) },
        confirmButton = {
            TextButton(onConfirm, Modifier.heightIn(min = Dimensions.TouchTarget)) { Text(action) }
        },
        dismissButton = {
            TextButton(onDismiss, Modifier.heightIn(min = Dimensions.TouchTarget)) {
                Text(stringResource(R.string.ui_cancel))
            }
        },
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ActionSheet(title: String, onDismiss: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(Spacing.Medium),
            verticalArrangement = Arrangement.spacedBy(Spacing.Small),
        ) {
            Text(title, Modifier.semantics { heading() }, style = MaterialTheme.typography.titleLarge)
            content()
        }
    }
}
