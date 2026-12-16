package com.shubhmangalmatrimony.app.preview

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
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

internal enum class MemberTab(@param:StringRes val label: Int) {
    Discover(R.string.preview_discover),
    Search(R.string.preview_search),
    Interests(R.string.preview_interests),
    Chats(R.string.preview_chats),
    Profile(R.string.preview_profile),
}

@Composable
internal fun MemberPreview(onClose: () -> Unit, onAppearance: () -> Unit, onLanguage: () -> Unit) {
    val nav = rememberNavController()
    val entry by nav.currentBackStackEntryAsState()
    val accepted = rememberSaveable { mutableStateOf(false) }
    val blocked = rememberSaveable { mutableStateOf(false) }
    val contactPending = rememberSaveable { mutableStateOf(false) }
    val messages = remember { mutableStateListOf<String>() }
    val shortlist = rememberSaveable(
        stateSaver = listSaver<List<String>, String>(save = { it }, restore = { it.toList() }),
    ) { mutableStateOf(emptyList()) }
    val active = MemberTab.entries.firstOrNull { tab ->
        entry?.destination?.hierarchy?.any { it.route == tab.name } == true
    } ?: MemberTab.Discover

    MemberScaffold(
        labels = MemberTab.entries.map { stringResource(it.label) },
        selectedIndex = active.ordinal,
        onSelected = { index ->
            val tab = MemberTab.entries[index]
            if (tab != active) nav.navigate(tab.name) {
                popUpTo(nav.graph.findStartDestination().id) { saveState = true }
                launchSingleTop = true
                restoreState = true
            }
        },
    ) { padding ->
        NavHost(
            nav,
            startDestination = MemberTab.Discover.name,
            modifier = Modifier.padding(padding).consumeWindowInsets(padding),
        ) {
            discoveryGraph(nav, shortlist, onClose) { profile ->
                val names = shortlist.value
                shortlist.value = if (profile.name in names) names - profile.name else names + profile.name
            }
            navigation(startDestination = "profile/home", route = MemberTab.Profile.name) {
                composable("profile/home") {
                    ScreenColumn {
                        ScreenBack(onClose)
                        ScreenHeading(stringResource(R.string.preview_profile))
                        PrimaryAction(stringResource(R.string.onboarding_open), { nav.navigate("profile/setup") })
                        HorizontalDivider()
                        Text(stringResource(R.string.profile_app_settings), style = MaterialTheme.typography.titleLarge)
                        SecondaryAction(stringResource(R.string.appearance), onAppearance)
                        SecondaryAction(stringResource(R.string.preview_language), onLanguage)
                        HorizontalDivider()
                        SecondaryAction(stringResource(R.string.safety_title), { nav.navigate("profile/safety") })
                    }
                }
                composable("profile/setup") { OnboardingPreview { nav.popBackStack() } }
                composable("profile/safety") {
                    SafetyCentre({ nav.popBackStack() }, { nav.navigate("profile/blocked") })
                }
                composable("profile/blocked") { BlockedProfiles(blocked.value) { nav.popBackStack() } }
            }
            navigation(startDestination = "interests/home", route = MemberTab.Interests.name) {
                composable("interests/home") {
                    InterestsPreview(accepted.value, blocked.value, onClose) { nav.navigate("interests/details") }
                }
                composable("interests/details") {
                    InterestDetail(
                        accepted.value,
                        blocked.value,
                        onAccept = { if (!blocked.value) accepted.value = true },
                        onBack = { nav.popBackStack() },
                    )
                }
            }
            navigation(startDestination = "chats/home", route = MemberTab.Chats.name) {
                composable("chats/home") {
                    ChatInbox(accepted.value && !blocked.value, { nav.navigate("chats/thread") }, onClose)
                }
                composable("chats/thread") {
                    ConversationPreview(
                        blocked.value,
                        messages,
                        onSend = { if (!blocked.value) messages.add(it) },
                        onBack = { nav.popBackStack() },
                        onInfo = { nav.navigate("chats/info") },
                    )
                }
                composable("chats/info") {
                    ConversationInfo(
                        blocked.value, contactPending.value,
                        onContactRequest = { if (!blocked.value) contactPending.value = true },
                        onBlock = {
                            blocked.value = true
                            contactPending.value = false
                        },
                        onBack = { nav.popBackStack() },
                    )
                }
            }
        }
    }
}

private fun NavGraphBuilder.discoveryGraph(
    nav: NavHostController,
    shortlist: State<List<String>>,
    onClose: () -> Unit,
    toggleShortlist: (SampleProfile) -> Unit,
) {
    navigation(startDestination = "discover/home", route = MemberTab.Discover.name) {
        val openProfile: (SampleProfile) -> Unit = { nav.navigate("discover/profile/${it.name}") }
        composable("discover/home") {
            DiscoverHome(onClose, { nav.navigate("discover/shelf/${it.name}") }, openProfile)
        }
        DiscoverShelf.entries.forEach { shelf ->
            composable("discover/shelf/${shelf.name}") {
                DiscoverShelfScreen(shelf, shortlist.value, { nav.popBackStack() }, openProfile)
            }
        }
        profileRoutes("discover", nav, shortlist, toggleShortlist)
    }
    navigation(startDestination = "search/home", route = MemberTab.Search.name) {
        composable("search/home") { SearchPreview(onClose) { nav.navigate("search/profile/${it.name}") } }
        profileRoutes("search", nav, shortlist, toggleShortlist)
    }
}

private fun NavGraphBuilder.profileRoutes(
    parent: String,
    nav: NavHostController,
    shortlist: State<List<String>>,
    toggleShortlist: (SampleProfile) -> Unit,
) {
    SampleProfile.entries.forEach { profile ->
        composable("$parent/profile/${profile.name}") {
            SampleProfileDetail(
                profile, profile.name in shortlist.value, { toggleShortlist(profile) }, { nav.popBackStack() },
            )
        }
    }
}
