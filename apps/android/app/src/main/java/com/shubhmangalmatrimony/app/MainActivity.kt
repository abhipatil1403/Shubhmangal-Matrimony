package com.shubhmangalmatrimony.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.core.view.WindowCompat
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import com.shubhmangalmatrimony.app.application.ShubhmangalApp
import com.shubhmangalmatrimony.app.core.design.ShubhmangalTheme
import com.shubhmangalmatrimony.app.data.settings.ThemePreferences
import com.shubhmangalmatrimony.app.feature.appearance.AppearanceViewModel

class MainActivity : ComponentActivity() {
    private val appearance by viewModels<AppearanceViewModel> {
        viewModelFactory {
            initializer {
                val preferences = ThemePreferences(applicationContext)
                AppearanceViewModel(preferences.read(), preferences::write)
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()

        setContent {
            val mode by appearance.theme.collectAsStateWithLifecycle()
            val darkTheme = mode.isDark(isSystemInDarkTheme())
            SideEffect {
                WindowCompat.getInsetsController(window, window.decorView).apply {
                    isAppearanceLightStatusBars = !darkTheme
                    isAppearanceLightNavigationBars = !darkTheme
                }
            }

            ShubhmangalTheme(darkTheme) {
                ShubhmangalApp(mode, appearance::selectTheme)
            }
        }
    }
}
