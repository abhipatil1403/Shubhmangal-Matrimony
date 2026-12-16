package com.shubhmangalmatrimony.app.data.settings

import android.content.Context
import androidx.core.content.edit
import com.shubhmangalmatrimony.app.core.settings.ThemeMode

internal class ThemePreferences(context: Context) {
    private val preferences = context.getSharedPreferences("appearance", Context.MODE_PRIVATE)

    fun read(): ThemeMode = ThemeMode.fromStorage(preferences.getString("theme", null))

    fun write(theme: ThemeMode) {
        preferences.edit { putString("theme", theme.storageValue) }
    }
}
