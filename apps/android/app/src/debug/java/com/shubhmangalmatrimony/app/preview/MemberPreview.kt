package com.shubhmangalmatrimony.app.preview

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.*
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
    val shortlist = rememberSaveable { mutableStateOf(arrayListOf<String>()) }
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
        NavHost(nav, startDestination = MemberTab.Discover.name, modifier = Modifier.padding(padding).consumeWindowInsets(padding)) {
            discoveryGraph(nav, shortlist, onClose) { profile ->
                val names = shortlist.value
                shortlist.value = ArrayList(if (profile.name in names) names - profile.name else names + profile.name)
            }
            navigation(startDestination = "profile/home", route = MemberTab.Profile.name) {
                composable("profile/home") {
                    ScreenColumn {
                        ScreenBack(onClose)
                        ScreenHeading(stringResource(R.string.preview_profile))
                        PrimaryAction(stringResource(R.string.onboarding_open), { nav.navigate("profile/setup") })
                        SecondaryAction(stringResource(R.string.appearance), onAppearance)
                        SecondaryAction(stringResource(R.string.preview_language), onLanguage)
                    }
                }
                composable("profile/setup") { OnboardingPreview { nav.popBackStack() } }
            }
            navigation(startDestination = "interests/home", route = MemberTab.Interests.name) {
                composable("interests/home") {
                    ScreenColumn {
                        ScreenBack(onClose)
                        ScreenHeading(stringResource(R.string.preview_interests))
                        StatusPanel(stringResource(R.string.preview_interests_empty), stringResource(R.string.preview_interests_body))
                    }
                }
            }
            navigation(startDestination = "chats/home", route = MemberTab.Chats.name) {
                composable("chats/home") {
                    ScreenColumn {
                        ScreenBack(onClose)
                        ScreenHeading(stringResource(R.string.preview_chats))
                        StatusPanel(stringResource(R.string.preview_chats_empty), stringResource(R.string.preview_chats_body))
                    }
                }
            }
        }
    }
}

private fun NavGraphBuilder.discoveryGraph(
    nav: NavHostController,
    shortlist: State<ArrayList<String>>,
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
    shortlist: State<ArrayList<String>>,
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
