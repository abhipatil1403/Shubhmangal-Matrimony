package com.shubhmangalmatrimony.app.feature.welcome

import android.app.LocaleManager
import android.content.Intent
import android.os.Build
import android.os.LocaleList
import android.provider.Settings
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*

@Composable
internal fun LanguageOptions(modifier: Modifier = Modifier) {
    val context = LocalContext.current
    if (Build.VERSION.SDK_INT >= 33) {
        val locales = context.getSystemService(LocaleManager::class.java)
        val configuration = LocalConfiguration.current
        val selected = locales.applicationLocales.toLanguageTags()
        val options = listOf(
            "" to stringResource(R.string.theme_system),
            "en" to "English",
            "mr" to "मराठी",
            "kn" to "ಕನ್ನಡ",
        )
        Column(modifier.selectableGroup().verticalScroll(rememberScrollState())) {
            options.forEach { (tag, label) ->
                val checked = tag == selected ||
                    (tag.isNotEmpty() && selected.isNotEmpty() && configuration.locales[0].language == tag)
                Row(
                    Modifier.fillMaxWidth().heightIn(min = Dimensions.TouchTarget)
                        .selectable(checked, role = Role.RadioButton) {
                            locales.applicationLocales = LocaleList.forLanguageTags(tag)
                        },
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.Small),
                ) {
                    RadioButton(checked, onClick = null)
                    Text(label)
                }
            }
        }
    } else {
        Column(modifier, verticalArrangement = Arrangement.spacedBy(Spacing.Small)) {
            Text(stringResource(R.string.welcome_device_language))
            SecondaryAction(stringResource(R.string.welcome_language), {
                context.startActivity(Intent(Settings.ACTION_LOCALE_SETTINGS))
            })
        }
    }
}
