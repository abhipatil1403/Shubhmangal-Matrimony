package com.shubhmangalmatrimony.app.feature.appearance

import com.shubhmangalmatrimony.app.core.settings.ThemeMode
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AppearanceViewModelTest {
    @Test
    fun restoredPreferenceAndSelectionsAreExposedAndOnlyChangesAreSaved() {
        val saved = mutableListOf<ThemeMode>()
        val viewModel = AppearanceViewModel(ThemeMode.Dark) { saved.add(it) }

        assertEquals(ThemeMode.Dark, viewModel.theme.value)
        viewModel.selectTheme(ThemeMode.Dark)
        viewModel.selectTheme(ThemeMode.Light)
        viewModel.selectTheme(ThemeMode.System)

        assertEquals(ThemeMode.System, viewModel.theme.value)
        assertEquals(listOf(ThemeMode.Light, ThemeMode.System), saved)
    }

    @Test
    fun storedValuesRoundTripAndMissingOrUnknownValuesFollowSystem() {
        ThemeMode.entries.forEach { mode ->
            assertEquals(mode, ThemeMode.fromStorage(mode.storageValue))
        }
        assertEquals(ThemeMode.System, ThemeMode.fromStorage(null))
        assertEquals(ThemeMode.System, ThemeMode.fromStorage("unknown"))
    }

    @Test
    fun forcedThemesOverrideTheSystemAppearance() {
        assertTrue(ThemeMode.System.isDark(systemIsDark = true))
        assertFalse(ThemeMode.System.isDark(systemIsDark = false))
        assertTrue(ThemeMode.Dark.isDark(systemIsDark = false))
        assertFalse(ThemeMode.Light.isDark(systemIsDark = true))
    }
}
