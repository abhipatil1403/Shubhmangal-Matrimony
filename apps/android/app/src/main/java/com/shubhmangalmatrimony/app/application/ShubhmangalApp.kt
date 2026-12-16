package com.shubhmangalmatrimony.app.application

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import com.shubhmangalmatrimony.app.core.settings.ThemeMode
import com.shubhmangalmatrimony.app.feature.welcome.WelcomeScreen

private const val WelcomeRoute = "welcome"

@Composable
internal fun ShubhmangalApp(theme: ThemeMode, onThemeSelected: (ThemeMode) -> Unit) {
    Surface(modifier = Modifier.fillMaxSize()) {
        NavHost(navController = rememberNavController(), startDestination = WelcomeRoute) {
            composable(WelcomeRoute) {
                WelcomeScreen(theme = theme, onThemeSelected = onThemeSelected) {
                    DesignPreviewEntry(theme, onThemeSelected)
                }
            }
        }
    }
}
