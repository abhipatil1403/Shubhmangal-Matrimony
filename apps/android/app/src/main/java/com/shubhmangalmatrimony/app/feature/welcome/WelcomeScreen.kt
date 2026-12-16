package com.shubhmangalmatrimony.app.feature.welcome

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.ScreenColumn
import com.shubhmangalmatrimony.app.core.design.SecondaryAction
import com.shubhmangalmatrimony.app.core.settings.ThemeMode
import com.shubhmangalmatrimony.app.feature.appearance.AppearanceDialog

@Composable
internal fun WelcomeScreen(
    theme: ThemeMode,
    onThemeSelected: (ThemeMode) -> Unit,
    actions: @Composable ColumnScope.() -> Unit = {},
) {
    var showAppearance by rememberSaveable { mutableStateOf(false) }

    ScreenColumn(centered = true) {
        Image(
            painter = painterResource(R.drawable.brand_wordmark),
            contentDescription = stringResource(R.string.app_name),
            contentScale = ContentScale.Crop,
            modifier = Modifier.widthIn(max = 380.dp).fillMaxWidth().aspectRatio(2.7f)
                .clip(MaterialTheme.shapes.small),
        )
        HorizontalDivider(Modifier.width(40.dp), color = MaterialTheme.colorScheme.secondary)
        Text(
            stringResource(R.string.welcome_title),
            modifier = Modifier.semantics { heading() },
            style = MaterialTheme.typography.headlineLarge,
            textAlign = TextAlign.Center,
        )
        SecondaryAction(stringResource(R.string.appearance), { showAppearance = true })
        actions()
    }

    if (showAppearance) {
        AppearanceDialog(theme, onThemeSelected, onDismiss = { showAppearance = false })
    }
}
