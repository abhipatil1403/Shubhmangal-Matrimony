package com.shubhmangalmatrimony.app.preview

import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*
import com.shubhmangalmatrimony.app.core.settings.ThemeMode
import com.shubhmangalmatrimony.app.feature.appearance.AppearanceDialog
import com.shubhmangalmatrimony.app.feature.welcome.LanguageOptions
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

internal const val PreviewHome = "preview"
private const val Language = "language"
private const val Members = "members"
private const val Delivery = "delivery"
private const val DeliveryInfo = "delivery-info"
private const val MembershipArtwork = "membership-artwork"

@Composable
internal fun PreviewGraph(theme: ThemeMode, onThemeSelected: (ThemeMode) -> Unit, onClose: () -> Unit, initial: String) {
    val nav = rememberNavController()
    val currentTheme by rememberUpdatedState(theme)
    var entered by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(initial) {
        if (!entered && initial != PreviewHome) nav.navigate(initial)
        entered = true
    }
    NavHost(nav, startDestination = PreviewHome) {
        composable(PreviewHome) { PreviewIndex(nav, onClose) }
        composable(Language) { LanguageScreen { nav.popBackStack() } }
        composable(MembershipArtwork) { MembershipArtworkPreview { nav.popBackStack() } }
        composable(Delivery) {
            DeliveryPreview({ nav.popBackStack() }, { nav.navigate(DeliveryInfo) })
        }
        composable(DeliveryInfo) {
            ScreenColumn {
                ScreenBack { nav.popBackStack() }
                ScreenHeading(stringResource(R.string.member_delivery_preview))
                Text(stringResource(R.string.connections_contact_body))
            }
        }
        composable(Members) {
            var showAppearance by rememberSaveable { mutableStateOf(false) }
            MemberPreview(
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
        SettingsRow(stringResource(R.string.preview_members), BrandIcon.Discover) { nav.navigate(Members) }
        SettingsRow(stringResource(R.string.preview_membership_artwork), BrandIcon.Gallery) {
            nav.navigate(MembershipArtwork)
        }
        SettingsRow(stringResource(R.string.member_delivery_preview), BrandIcon.Chat) { nav.navigate(Delivery) }
        HorizontalDivider()
        Text(stringResource(R.string.auth_preview_entry_group), style = MaterialTheme.typography.titleLarge)
        Column {
            SettingsRow(stringResource(R.string.preview_language), BrandIcon.Language) { nav.navigate(Language) }
            listOf(
                AuthPage.SignIn, AuthPage.Create, AuthPage.Confirm, AuthPage.Pending,
                AuthPage.Forgot, AuthPage.Reset, AuthPage.ExpiredLink, AuthPage.SessionExpired, AuthPage.Policy,
            ).forEach { page ->
                SettingsRow(stringResource(page.heading), BrandIcon.Mail) { nav.navigate(page.name) }
            }
        }
        HorizontalDivider()
        Text(stringResource(R.string.auth_preview_status_group), style = MaterialTheme.typography.titleLarge)
        Column {
            listOf(AuthPage.Restricted, AuthPage.Maintenance, AuthPage.Update).forEach { page ->
                SettingsRow(stringResource(page.heading), BrandIcon.Shield) { nav.navigate(page.name) }
            }
        }
    }
}

@Composable
private fun DeliveryPreview(onBack: () -> Unit, onInfo: () -> Unit) {
    val sample = stringResource(R.string.member_delivery_message)
    val messages = remember {
        mutableStateListOf(PreviewMessage(sample, System.currentTimeMillis(), PreviewDelivery.Failed))
    }
    val scope = rememberCoroutineScope()
    ConversationPreview(
        blocked = false, messages = messages,
        onSend = { messages.add(PreviewMessage(it, System.currentTimeMillis())) },
        onBack = onBack, onInfo = onInfo,
        onRetry = { index ->
            val message = messages[index]
            if (message.delivery == PreviewDelivery.Failed) {
                messages[index] = message.copy(delivery = PreviewDelivery.Pending)
                scope.launch {
                    delay(600)
                    messages[index] = message.copy(delivery = PreviewDelivery.Sent)
                }
            }
        },
    )
}

@Composable
private fun LanguageScreen(onBack: () -> Unit) {
    ScreenColumn {
        ScreenBack(onBack)
        IconTile(BrandIcon.Language)
        ScreenHeading(stringResource(R.string.preview_language))
        LanguageOptions(Modifier.fillMaxWidth())
    }
}
