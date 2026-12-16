package com.shubhmangalmatrimony.app.feature.welcome

import androidx.annotation.StringRes
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.colorResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*
import com.shubhmangalmatrimony.app.core.settings.ThemeMode
import com.shubhmangalmatrimony.app.feature.appearance.AppearanceDialog

internal data class WelcomeUtility(@param:StringRes val label: Int, val icon: BrandIcon, val onClick: () -> Unit)

@Composable
internal fun BrandWordmark(modifier: Modifier = Modifier) {
    val dark = MaterialTheme.colorScheme.surface.luminance() < 0.5f
    Image(
        painterResource(if (dark) R.drawable.wordmark_night else R.drawable.wordmark_transparent),
        contentDescription = stringResource(R.string.app_name),
        modifier = modifier.aspectRatio(3f),
        contentScale = ContentScale.Fit,
    )
}

@Composable
internal fun WelcomeScreen(
    theme: ThemeMode,
    onThemeSelected: (ThemeMode) -> Unit,
    onCreate: (() -> Unit)?,
    onSignIn: (() -> Unit)?,
    utilities: List<WelcomeUtility>? = null,
) {
    var appearance by rememberSaveable { mutableStateOf(false) }
    var language by rememberSaveable { mutableStateOf(false) }
    var entered by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { entered = true }

    val logoAlpha by animateFloatAsState(if (entered) 1f else 0f, tween(260), label = "welcome logo")
    val headingAlpha by animateFloatAsState(if (entered) 1f else 0f, tween(300, 55), label = "welcome headline")
    val actionsAlpha by animateFloatAsState(if (entered) 1f else 0f, tween(240, 175), label = "welcome actions")
    val dark = MaterialTheme.colorScheme.surface.luminance() < 0.5f
    val headlineColor = if (dark) MaterialTheme.colorScheme.onSurface else colorResource(R.color.brand_burgundy)
    val fontScale = LocalDensity.current.fontScale
    val utilityItems = listOf(WelcomeUtility(R.string.appearance, BrandIcon.Appearance) { appearance = true }) +
        (utilities ?: listOf(WelcomeUtility(R.string.welcome_language, BrandIcon.Language) { language = true }))

    BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        val wide = maxWidth >= 600.dp
        val logoWidth = (maxWidth * 0.66f).coerceAtMost(288.dp)
        val top = (maxHeight * 0.12f).coerceIn(60.dp, 128.dp)
        val bottom = (maxHeight * 0.105f).coerceIn(38.dp, 106.dp)
        val reserveSilk = !dark && (maxHeight < 720.dp || fontScale > 1.25f)
        val titleStyle = if (maxWidth < 360.dp) MaterialTheme.typography.displayMedium else MaterialTheme.typography.displayLarge
        if (!dark) {
            Image(
                painterResource(R.drawable.welcome_background_light),
                contentDescription = null,
                modifier = Modifier.fillMaxSize(),
                contentScale = if (wide) ContentScale.Fit else ContentScale.Crop,
                alignment = Alignment.BottomCenter,
            )
        }
        Column(
            Modifier.widthIn(max = 440.dp).fillMaxWidth().safeDrawingPadding()
                .padding(bottom = if (reserveSilk) bottom else 0.dp)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = if (maxWidth < 360.dp) 28.dp else 30.dp)
                .padding(top = top, bottom = if (reserveSilk) 16.dp else bottom),
        ) {
            BrandWordmark(Modifier.width(logoWidth).align(Alignment.CenterHorizontally).graphicsLayer { alpha = logoAlpha })
            Spacer(Modifier.height(24.dp))
            val line = stringResource(R.string.welcome_together)
            val next = stringResource(R.string.welcome_begins)
            val emphasis = stringResource(R.string.welcome_here)
            Column(Modifier.graphicsLayer {
                alpha = headingAlpha
                translationY = (1f - headingAlpha) * 8.dp.toPx()
            }) {
                Text(
                    buildAnnotatedString {
                        append(line)
                        append("\n")
                        append(next)
                        if (next.isNotEmpty() && emphasis.isNotEmpty()) append(" ")
                        withStyle(SpanStyle(fontStyle = FontStyle.Italic)) { append(emphasis) }
                    },
                    Modifier.semantics { heading() },
                    color = headlineColor,
                    style = titleStyle,
                )
                Spacer(Modifier.height(14.dp))
                HorizontalDivider(Modifier.width(42.dp), color = colorResource(R.color.brand_champagne))
                Spacer(Modifier.height(12.dp))
                Text(
                    stringResource(R.string.welcome_support), style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurface,
                )
            }
            Spacer(Modifier.height(16.dp))
            val features = listOf(
                BrandIcon.People to R.string.welcome_community,
                BrandIcon.Shield to R.string.welcome_privacy,
                BrandIcon.Heart to R.string.welcome_respect,
            )
            features.forEachIndexed { index, (icon, label) ->
                val alpha by animateFloatAsState(if (entered) 1f else 0f, tween(220, 110 + index * 38), label = "welcome feature")
                Row(
                    Modifier.graphicsLayer { this.alpha = alpha }.padding(vertical = 3.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Surface(shape = MaterialTheme.shapes.small, color = MaterialTheme.colorScheme.primaryContainer) {
                        BrandGlyph(icon, Modifier.padding(6.dp).size(17.dp), tint = MaterialTheme.colorScheme.onPrimaryContainer)
                    }
                    Text(
                        stringResource(label),
                        color = MaterialTheme.colorScheme.onSurface,
                        style = MaterialTheme.typography.labelLarge.copy(lineBreak = LineBreak.Paragraph, hyphens = Hyphens.Auto),
                    )
                }
            }
            Spacer(Modifier.height(17.dp))
            Column(
                Modifier.fillMaxWidth().graphicsLayer { alpha = actionsAlpha },
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (onCreate != null) {
                    PrimaryAction(stringResource(R.string.welcome_create), onCreate, Modifier.fillMaxWidth(), icon = BrandIcon.Forward)
                }
                if (onSignIn != null) {
                    SecondaryAction(stringResource(R.string.welcome_sign_in), onSignIn, Modifier.fillMaxWidth())
                }
            }
            Spacer(Modifier.height(12.dp))
            if (fontScale > 1.35f) {
                Surface(shape = MaterialTheme.shapes.small, color = MaterialTheme.colorScheme.surface.copy(alpha = 0.94f)) {
                    Column(Modifier.padding(horizontal = Spacing.XSmall)) {
                        utilityItems.forEach { item ->
                            SettingsRow(stringResource(item.label), item.icon, onClick = item.onClick)
                        }
                    }
                }
            } else {
                Row(
                    Modifier.fillMaxWidth().height(IntrinsicSize.Min),
                    horizontalArrangement = Arrangement.SpaceEvenly,
                ) {
                    utilityItems.forEachIndexed { index, item ->
                        if (index > 0) VerticalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                        UtilityAction(stringResource(item.label), item.icon, item.onClick, Modifier.weight(1f))
                    }
                }
            }
        }
    }
    if (appearance) AppearanceDialog(theme, onThemeSelected, onDismiss = { appearance = false })
    if (language) AlertDialog(
        onDismissRequest = { language = false },
        title = { Text(stringResource(R.string.welcome_language)) },
        text = { LanguageOptions(Modifier.heightIn(max = 350.dp).verticalScroll(rememberScrollState())) },
        confirmButton = { TextButton({ language = false }) { Text(stringResource(R.string.done)) } },
    )
}
