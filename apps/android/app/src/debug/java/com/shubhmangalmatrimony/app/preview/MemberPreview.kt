package com.shubhmangalmatrimony.app.preview

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.navigation.NavDestination.Companion.hierarchy
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.navigation.NavGraphBuilder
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
        NavHost(nav, startDestination = MemberTab.Discover.name, modifier = Modifier.padding(padding)) {
            MemberTab.entries.forEach { tab ->
                memberSection(tab, onClose, onAppearance, onLanguage)
            }
        }
    }
}

private fun NavGraphBuilder.memberSection(
    tab: MemberTab,
    onClose: () -> Unit,
    onAppearance: () -> Unit,
    onLanguage: () -> Unit,
) {
    val home = "${tab.name}/home"
    navigation(startDestination = home, route = tab.name) {
        composable(home) {
            ScreenColumn {
                ScreenBack(onClose)
                ScreenHeading(stringResource(tab.label))
                when (tab) {
                    MemberTab.Discover -> StatusPanel(
                        stringResource(R.string.preview_discover_empty), stringResource(R.string.preview_discover_body),
                    )
                    MemberTab.Search -> StatusPanel(
                        stringResource(R.string.preview_search_empty), stringResource(R.string.preview_search_body),
                    )
                    MemberTab.Interests -> StatusPanel(
                        stringResource(R.string.preview_interests_empty), stringResource(R.string.preview_interests_body),
                    )
                    MemberTab.Chats -> StatusPanel(
                        stringResource(R.string.preview_chats_empty), stringResource(R.string.preview_chats_body),
                    )
                    MemberTab.Profile -> {
                        SecondaryAction(stringResource(R.string.appearance), onAppearance)
                        SecondaryAction(stringResource(R.string.preview_language), onLanguage)
                    }
                }
            }
        }
    }
}
