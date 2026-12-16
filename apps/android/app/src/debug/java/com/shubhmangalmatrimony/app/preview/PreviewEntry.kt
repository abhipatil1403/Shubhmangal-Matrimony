package com.shubhmangalmatrimony.app.preview

import android.app.LocaleManager
import android.content.Intent
import android.os.Build
import android.os.LocaleList
import android.provider.Settings
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*
import com.shubhmangalmatrimony.app.core.settings.ThemeMode
import com.shubhmangalmatrimony.app.feature.appearance.AppearanceDialog

internal const val PreviewHome = "preview"
private const val Language = "language"
private const val Members = "members"

@Composable
internal fun ScreenPreviewEntry(theme: ThemeMode, onThemeSelected: (ThemeMode) -> Unit) {
    var open by rememberSaveable { mutableStateOf(false) }
    SecondaryAction(stringResource(R.string.preview_hub), { open = true })
    if (open) {
        Dialog(
            onDismissRequest = { open = false },
            properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
        ) {
            Surface(Modifier.fillMaxSize()) {
                PreviewGraph(theme, onThemeSelected, onClose = { open = false })
            }
        }
    }
}

@Composable
private fun PreviewGraph(theme: ThemeMode, onThemeSelected: (ThemeMode) -> Unit, onClose: () -> Unit) {
    val nav = rememberNavController()
    val currentTheme by rememberUpdatedState(theme)
    NavHost(nav, startDestination = PreviewHome) {
        composable(PreviewHome) { PreviewIndex(nav, onClose) }
        composable(Language) { LanguageScreen { nav.popBackStack() } }
        composable(Members) {
            var showAppearance by rememberSaveable { mutableStateOf(false) }
            MemberPreview(
                onClose = { nav.popBackStack() },
                onAppearance = { showAppearance = true },
                onLanguage = { nav.navigate(Language) },
            )
            if (showAppearance) {
                AppearanceDialog(currentTheme, onThemeSelected, onDismiss = { showAppearance = false })
            }
        }
        authPreviewRoutes(nav)
    }
}

@Composable
private fun PreviewIndex(nav: NavHostController, onClose: () -> Unit) {
    ScreenColumn {
        ScreenBack(onClose)
        ScreenHeading(stringResource(R.string.preview_hub))
        Text(stringResource(R.string.preview_notice), color = MaterialTheme.colorScheme.onSurfaceVariant)
        PrimaryAction(stringResource(R.string.preview_sign_in), { nav.navigate(AuthPage.SignIn.name) })
        SecondaryAction(stringResource(R.string.preview_members), { nav.navigate(Members) })
        HorizontalDivider()
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.XSmall)) {
            SecondaryAction(stringResource(R.string.preview_language), { nav.navigate(Language) })
            listOf(
                AuthPage.Create, AuthPage.Confirm, AuthPage.Forgot, AuthPage.Reset,
                AuthPage.Restricted, AuthPage.Maintenance, AuthPage.Update,
            ).forEach { page ->
                TextButton({ nav.navigate(page.name) }, Modifier.heightIn(min = Dimensions.TouchTarget)) {
                    Text(stringResource(page.heading))
                }
            }
        }
    }
}

@Composable
private fun LanguageScreen(onBack: () -> Unit) {
    val context = LocalContext.current
    ScreenColumn {
        ScreenBack(onBack)
        ScreenHeading(stringResource(R.string.preview_language))
        if (Build.VERSION.SDK_INT >= 33) {
            val locales = context.getSystemService(LocaleManager::class.java)
            var selected by remember { mutableStateOf(locales.applicationLocales.toLanguageTags()) }
            val options = listOf(
                "" to stringResource(R.string.theme_system),
                "en" to "English",
                "mr" to "मराठी",
                "kn" to "ಕನ್ನಡ",
            )
            Column(Modifier.selectableGroup()) {
                options.forEach { (tag, label) ->
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = Dimensions.TouchTarget)
                            .selectable(selected == tag, role = Role.RadioButton) {
                                selected = tag
                                locales.applicationLocales = LocaleList.forLanguageTags(tag)
                            },
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.Small),
                    ) {
                        RadioButton(selected == tag, onClick = null)
                        Text(label)
                    }
                }
            }
        } else {
            Text(stringResource(R.string.preview_device_language_body))
            SecondaryAction(stringResource(R.string.preview_device_language), {
                context.startActivity(Intent(Settings.ACTION_LOCALE_SETTINGS))
            })
        }
    }
}
