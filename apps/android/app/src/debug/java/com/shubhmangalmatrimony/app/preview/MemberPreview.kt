package com.shubhmangalmatrimony.app.preview

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.navigation.NavDestination.Companion.hierarchy
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.navigation.NavGraphBuilder
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.navigation
import androidx.navigation.compose.rememberNavController
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

internal enum class MemberTab(@param:StringRes val label: Int, val icon: BrandIcon) {
    Discover(R.string.preview_discover, BrandIcon.Discover),
    Search(R.string.preview_search, BrandIcon.Search),
    Interests(R.string.preview_interests, BrandIcon.Heart),
    Chats(R.string.preview_chats, BrandIcon.Chat),
    Profile(R.string.preview_profile, BrandIcon.Profile),
}

@Composable
private fun rememberPreviewNames() = rememberSaveable(
    stateSaver = listSaver<List<String>, String>(save = { it }, restore = { it.toList() }),
) { mutableStateOf(emptyList()) }

@Composable
internal fun MemberPreview(onAppearance: () -> Unit, onLanguage: () -> Unit) {
    val nav = rememberNavController()
    val entry by nav.currentBackStackEntryAsState()
    val accepted = rememberSaveable { mutableStateOf(false) }
    val declined = rememberSaveable { mutableStateOf(false) }
    val blocked = rememberPreviewNames()
    val contactPending = rememberSaveable { mutableStateOf(false) }
    val messages = remember { mutableStateListOf<PreviewMessage>() }
    val scope = rememberCoroutineScope()
    val shortlist = rememberPreviewNames()
    val sent = rememberPreviewNames()
    val active = MemberTab.entries.firstOrNull { tab ->
        entry?.destination?.hierarchy?.any { it.route == tab.name } == true
    } ?: MemberTab.Discover

    fun select(tab: MemberTab) {
        nav.navigate(tab.name) {
            popUpTo(nav.graph.findStartDestination().id) { saveState = true }
            launchSingleTop = true
            restoreState = true
        }
    }
    fun block(profile: SampleProfile) {
        if (profile.name in blocked.value) return
        blocked.value = blocked.value + profile.name
        shortlist.value = shortlist.value - profile.name
        sent.value = sent.value - profile.name
        if (profile == SampleProfile.Anagha) contactPending.value = false
    }

    MemberScaffold(
        labels = MemberTab.entries.map { stringResource(it.label) },
        icons = MemberTab.entries.map { it.icon },
        selectedIndex = active.ordinal,
        onSelected = { index -> if (index != active.ordinal) select(MemberTab.entries[index]) },
    ) { padding ->
        NavHost(
            nav,
            startDestination = MemberTab.Discover.name,
            modifier = Modifier.padding(padding).consumeWindowInsets(padding),
        ) {
            discoveryGraph(
                nav, shortlist, sent, blocked, openSearch = { select(MemberTab.Search) },
                onBlock = ::block,
            )
            navigation(startDestination = "profile/home", route = MemberTab.Profile.name) {
                composable("profile/home") {
                    AccountPreview(
                        onSetup = { nav.navigate("profile/setup") },
                        onShortlist = { select(MemberTab.Discover); nav.navigate("discover/shelf/Shortlist") },
                        onAppearance = onAppearance,
                        onLanguage = onLanguage,
                        onSafety = { nav.navigate("profile/safety") },
                    )
                }
                composable("profile/setup") { OnboardingPreview { nav.popBackStack() } }
                composable("profile/safety") {
                    SafetyCentre({ nav.popBackStack() }, { nav.navigate("profile/blocked") })
                }
                composable("profile/blocked") { BlockedProfiles(blocked.value) { nav.popBackStack() } }
            }
            navigation(startDestination = "interests/home", route = MemberTab.Interests.name) {
                composable("interests/home") {
                    InterestsPreview(
                        accepted.value, declined.value, SampleProfile.Anagha.name in blocked.value, sent.value,
                        onOpen = { nav.navigate("interests/details") },
                        onWithdraw = { profile -> sent.value = sent.value - profile.name },
                    )
                }
                composable("interests/details") {
                    InterestDetail(
                        accepted.value, SampleProfile.Anagha.name in blocked.value,
                        onAccept = { if (SampleProfile.Anagha.name !in blocked.value) accepted.value = true },
                        onDecline = { declined.value = true; nav.popBackStack() },
                        onBack = { nav.popBackStack() },
                    )
                }
            }
            navigation(startDestination = "chats/home", route = MemberTab.Chats.name) {
                composable("chats/home") {
                    ChatInbox(accepted.value && SampleProfile.Anagha.name !in blocked.value, messages.lastOrNull()) {
                        nav.navigate("chats/thread")
                    }
                }
                composable("chats/thread") {
                    ConversationPreview(
                        SampleProfile.Anagha.name in blocked.value,
                        messages,
                        onSend = {
                            if (accepted.value && SampleProfile.Anagha.name !in blocked.value) {
                                val message = PreviewMessage(it, System.currentTimeMillis(), PreviewDelivery.Pending)
                                messages.add(message)
                                scope.launch {
                                    delay(300)
                                    val index = messages.indexOf(message)
                                    if (index >= 0 && SampleProfile.Anagha.name !in blocked.value) {
                                        messages[index] = message.copy(delivery = PreviewDelivery.Sent)
                                    }
                                }
                            }
                        },
                        onBack = { nav.popBackStack() },
                        onInfo = { nav.navigate("chats/info") },
                    )
                }
                composable("chats/info") {
                    ConversationInfo(
                        SampleProfile.Anagha, SampleProfile.Anagha.name in blocked.value, contactPending.value,
                        onContactRequest = {
                            if (accepted.value && SampleProfile.Anagha.name !in blocked.value) contactPending.value = true
                        },
                        onBlock = { block(SampleProfile.Anagha) },
                        onBack = { nav.popBackStack() },
                    )
                }
            }
        }
    }
}

private fun NavGraphBuilder.discoveryGraph(
    nav: NavHostController,
    shortlist: MutableState<List<String>>,
    sent: MutableState<List<String>>,
    blocked: State<List<String>>,
    openSearch: () -> Unit,
    onBlock: (SampleProfile) -> Unit,
) {
    val toggle: (SampleProfile) -> Unit = { profile ->
        val names = shortlist.value
        if (profile.name !in blocked.value) {
            shortlist.value = if (profile.name in names) names - profile.name else names + profile.name
        }
    }
    for (tab in listOf(MemberTab.Discover, MemberTab.Search)) {
        val parent = tab.name.lowercase()
        navigation(startDestination = "$parent/home", route = tab.name) {
            val open: (SampleProfile) -> Unit = { nav.navigate("$parent/profile/${it.name}") }
            composable("$parent/home") {
                if (tab == MemberTab.Discover) DiscoverHome(
                    shortlist.value, blocked.value, openSearch, { nav.navigate("discover/shelf/${it.name}") }, open, toggle,
                ) else SearchPreview(shortlist.value, blocked.value, open, toggle)
            }
            if (tab == MemberTab.Discover) DiscoverShelf.entries.forEach { shelf ->
                composable("discover/shelf/${shelf.name}") {
                    DiscoverShelfScreen(shelf, shortlist.value, blocked.value, { nav.popBackStack() }, open, toggle)
                }
            }
            SampleProfile.entries.forEach { profile ->
                composable("$parent/profile/${profile.name}") {
                    if (profile.name in blocked.value) {
                        ScreenColumn {
                            ScreenBack { nav.popBackStack() }
                            IconTile(BrandIcon.Shield)
                            StatusPanel(stringResource(R.string.connections_blocked), stringResource(R.string.member_unavailable_body))
                        }
                    } else {
                        SampleProfileDetail(
                            profile, profile.name in shortlist.value, { toggle(profile) }, { nav.popBackStack() },
                            interestSent = profile.name in sent.value,
                            onInterest = { if (profile.name !in sent.value) sent.value = sent.value + profile.name },
                            onSafety = { nav.navigate("$parent/safety/${profile.name}") },
                        )
                    }
                }
                composable("$parent/safety/${profile.name}") {
                    ConversationInfo(
                        profile, profile.name in blocked.value, contactPending = false, onContactRequest = null,
                        onBlock = { onBlock(profile); nav.popBackStack() }, onBack = { nav.popBackStack() },
                    )
                }
            }
        }
    }
}
