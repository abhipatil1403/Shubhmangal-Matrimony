package com.shubhmangalmatrimony.app.application

import androidx.compose.runtime.Composable
import com.shubhmangalmatrimony.app.core.settings.ThemeMode
import com.shubhmangalmatrimony.app.feature.welcome.WelcomeScreen

@Composable
internal fun WelcomeEntry(theme: ThemeMode, onThemeSelected: (ThemeMode) -> Unit) {
    WelcomeScreen(theme, onThemeSelected, onCreate = null, onSignIn = null, utilities = null)
}
