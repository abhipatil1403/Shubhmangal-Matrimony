package com.shubhmangalmatrimony.app.feature.appearance

import androidx.lifecycle.ViewModel
import com.shubhmangalmatrimony.app.core.settings.ThemeMode
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow

internal class AppearanceViewModel(
    initialTheme: ThemeMode,
    private val saveTheme: (ThemeMode) -> Unit,
) : ViewModel() {
    private val selectedTheme = MutableStateFlow(initialTheme)
    val theme = selectedTheme.asStateFlow()

    fun selectTheme(theme: ThemeMode) {
        if (theme == selectedTheme.value) return
        saveTheme(theme)
        selectedTheme.value = theme
    }
}
