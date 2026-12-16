package com.shubhmangalmatrimony.app.application

import androidx.compose.foundation.layout.*
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.activity.ComponentActivity
import androidx.activity.compose.LocalActivity
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import com.shubhmangalmatrimony.app.BuildConfig
import com.shubhmangalmatrimony.app.data.auth.KeystoreRefreshTokenStore
import com.shubhmangalmatrimony.app.data.auth.MemberSessions
import com.shubhmangalmatrimony.app.data.auth.SupabasePasswordSessions
import com.shubhmangalmatrimony.app.feature.member.MemberJourney
import com.shubhmangalmatrimony.app.feature.member.MemberViewModel
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*
import com.shubhmangalmatrimony.app.core.settings.ThemeMode
import com.shubhmangalmatrimony.app.preview.PreviewDialog
import com.shubhmangalmatrimony.app.preview.AuthPage
import com.shubhmangalmatrimony.app.preview.PreviewGraph
import com.shubhmangalmatrimony.app.preview.PreviewHome
import com.shubhmangalmatrimony.app.feature.welcome.WelcomeScreen
import com.shubhmangalmatrimony.app.feature.welcome.WelcomeUtility

@Composable
internal fun WelcomeEntry(theme: ThemeMode, onThemeSelected: (ThemeMode) -> Unit) {
    if (BuildConfig.ISOLATED_MEMBER_APP) {
        val activity = LocalActivity.current as ComponentActivity
        val model = remember(activity) {
            val factory = viewModelFactory {
                initializer {
                    val api = SupabasePasswordSessions.isolated(photos = BuildConfig.ISOLATED_PHOTO_APP)
                    val signals = BuildConfig.ISOLATED_REALTIME_ANON_KEY.takeIf(String::isNotEmpty)?.let(::IsolatedMemberChatSignals)
                    MemberViewModel(api, MemberSessions(api, KeystoreRefreshTokenStore(activity.applicationContext)), signals)
                }
            }
            ViewModelProvider(activity, factory)[MemberViewModel::class.java]
        }
        MemberJourney(model, theme, onThemeSelected)
        return
    }
    var open by rememberSaveable { mutableStateOf(false) }
    var route by rememberSaveable { mutableStateOf<String?>(null) }
    WelcomeScreen(
        theme, onThemeSelected,
        onCreate = { route = AuthPage.Create.name },
        onSignIn = { route = AuthPage.SignIn.name },
        utilities = listOf(
            WelcomeUtility(R.string.gallery_title, BrandIcon.Gallery) { open = true },
            WelcomeUtility(R.string.preview_hub, BrandIcon.Grid) { route = PreviewHome },
        ),
    )
    if (open) {
        PreviewDialog(onDismiss = { open = false }) {
            Gallery { open = false }
        }
    }
    route?.let { initial ->
        PreviewDialog(onDismiss = { route = null }) {
            PreviewGraph(theme, onThemeSelected, onClose = { route = null }, initial)
        }
    }
}

@Composable
private fun Gallery(onBack: () -> Unit) {
    var name by rememberSaveable { mutableStateOf("") }
    var showError by rememberSaveable { mutableStateOf(false) }
    var sheet by rememberSaveable { mutableStateOf(false) }
    var confirm by rememberSaveable { mutableStateOf(false) }

    ScreenColumn {
        ScreenBack(onBack)
        ScreenHeading(stringResource(R.string.gallery_title))
        FormField(
            label = stringResource(R.string.gallery_name),
            value = name,
            onValueChange = { name = it },
            errorText = if (showError && name.isBlank()) stringResource(R.string.gallery_required) else null,
        )
        PrimaryAction(stringResource(R.string.gallery_check), { showError = true }, Modifier.fillMaxWidth())
        SecondaryAction(stringResource(R.string.gallery_confirmation), { confirm = true })
        ProfileSummary(
            stringResource(R.string.gallery_sample_profile),
            stringResource(R.string.gallery_sample_details),
            onOpen = { sheet = true },
        )
        HorizontalDivider()
        StatusPanel(stringResource(R.string.ui_loading), stringResource(R.string.gallery_loading), loading = true)
        StatusPanel(stringResource(R.string.gallery_empty), stringResource(R.string.gallery_empty_detail))
        StatusPanel(stringResource(R.string.gallery_offline), stringResource(R.string.gallery_offline_detail))
        StatusPanel(
            stringResource(R.string.gallery_error),
            stringResource(R.string.gallery_error_detail),
            actionLabel = stringResource(R.string.gallery_confirmation),
            onAction = { confirm = true },
        )
    }
    if (sheet) ActionSheet(stringResource(R.string.gallery_sample_profile), { sheet = false }) {
        Text(stringResource(R.string.gallery_sample_details))
        SecondaryAction(stringResource(R.string.done), { sheet = false })
    }
    if (confirm) ConfirmDialog(
        stringResource(R.string.gallery_confirmation),
        stringResource(R.string.gallery_confirmation_detail),
        stringResource(R.string.done),
        onDismiss = { confirm = false },
        onConfirm = { confirm = false },
    )
}
