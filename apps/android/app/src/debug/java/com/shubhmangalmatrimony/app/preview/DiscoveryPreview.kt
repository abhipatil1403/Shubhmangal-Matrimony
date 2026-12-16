package com.shubhmangalmatrimony.app.preview

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*

internal enum class SampleProfile(
    @param:StringRes val displayName: Int,
    val age: Int,
    @param:StringRes val city: Int,
    @param:StringRes val work: Int,
    @param:StringRes val introduction: Int,
) {
    Anagha(R.string.sample_anagha, 29, R.string.sample_pune, R.string.sample_architect, R.string.sample_architect_intro),
    Nikhil(R.string.sample_nikhil, 31, R.string.sample_belagavi, R.string.sample_teacher, R.string.sample_teacher_intro),
}

internal enum class DiscoverShelf(@param:StringRes val title: Int) {
    Recommended(R.string.discovery_recommended),
    Recent(R.string.discovery_recent),
    New(R.string.discovery_new),
    Shortlist(R.string.discovery_shortlisted),
}

@Composable
internal fun DiscoverHome(onBack: () -> Unit, onShelf: (DiscoverShelf) -> Unit, onOpen: (SampleProfile) -> Unit) {
    val featured = SampleProfile.Anagha
    ScreenColumn {
        ScreenBack(onBack)
        ScreenHeading(stringResource(R.string.preview_discover))
        Text(stringResource(R.string.discovery_preview_notice), color = MaterialTheme.colorScheme.onSurfaceVariant)
        HorizontalDivider()
        Text(stringResource(R.string.discovery_recommended), style = MaterialTheme.typography.titleLarge)
        ProfileSummary(stringResource(featured.displayName), summary(featured), onOpen = { onOpen(featured) })
        Text(stringResource(featured.introduction), style = MaterialTheme.typography.bodyLarge)
        SecondaryAction(stringResource(R.string.discovery_view_all), { onShelf(DiscoverShelf.Recommended) })
        HorizontalDivider()
        listOf(DiscoverShelf.Recent, DiscoverShelf.New, DiscoverShelf.Shortlist).forEach { shelf ->
            SecondaryAction(stringResource(shelf.title), { onShelf(shelf) })
        }
    }
}

@Composable
internal fun DiscoverShelfScreen(
    shelf: DiscoverShelf,
    shortlist: List<String>,
    onBack: () -> Unit,
    onOpen: (SampleProfile) -> Unit,
) {
    val profiles = when (shelf) {
        DiscoverShelf.Recommended -> SampleProfile.entries
        DiscoverShelf.Recent -> listOf(SampleProfile.Nikhil)
        DiscoverShelf.New -> listOf(SampleProfile.Anagha)
        DiscoverShelf.Shortlist -> SampleProfile.entries.filter { it.name in shortlist }
    }
    ScreenColumn {
        ScreenBack(onBack)
        ScreenHeading(stringResource(shelf.title))
        Text(stringResource(R.string.discovery_preview_notice), color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (profiles.isEmpty()) {
            StatusPanel(stringResource(R.string.discovery_no_saved), stringResource(R.string.discovery_no_saved_body))
        } else {
            profiles.forEach { profile ->
                ProfileSummary(stringResource(profile.displayName), summary(profile), onOpen = { onOpen(profile) })
            }
        }
    }
}

@Composable
internal fun SampleProfileDetail(
    profile: SampleProfile,
    shortlisted: Boolean,
    onShortlist: () -> Unit,
    onBack: () -> Unit,
) {
    var showExplanation by rememberSaveable { mutableStateOf(false) }
    ScreenColumn {
        ScreenBack(onBack)
        Surface(color = MaterialTheme.colorScheme.surfaceContainerLow, modifier = Modifier.fillMaxWidth()) {
            Column(Modifier.padding(vertical = Spacing.Large, horizontal = Spacing.Medium),
                verticalArrangement = Arrangement.spacedBy(Spacing.Small)) {
                Text(stringResource(R.string.discovery_sample_label), color = MaterialTheme.colorScheme.onSurfaceVariant)
                ScreenHeading(stringResource(profile.displayName))
                Text(summary(profile), style = MaterialTheme.typography.bodyLarge)
            }
        }
        Text(stringResource(R.string.discovery_about), style = MaterialTheme.typography.titleLarge)
        Text(stringResource(profile.introduction), style = MaterialTheme.typography.bodyLarge)
        PrimaryAction(
            stringResource(if (shortlisted) R.string.discovery_remove_shortlist else R.string.discovery_add_shortlist),
            onShortlist,
            Modifier.fillMaxWidth(),
        )
        SecondaryAction(stringResource(R.string.discovery_explanation), { showExplanation = true })
    }
    if (showExplanation) ActionSheet(stringResource(R.string.discovery_explanation), { showExplanation = false }) {
        Text(stringResource(R.string.discovery_explanation_body))
        SecondaryAction(stringResource(R.string.done), { showExplanation = false })
    }
}

@Composable
internal fun SearchPreview(onBack: () -> Unit, onOpen: (SampleProfile) -> Unit) {
    var query by rememberSaveable { mutableStateOf("") }
    var appliedQuery by rememberSaveable { mutableStateOf("") }
    var city by rememberSaveable { mutableIntStateOf(0) }
    var appliedCity by rememberSaveable { mutableIntStateOf(0) }
    var showFilters by rememberSaveable { mutableStateOf(false) }
    var searched by rememberSaveable { mutableStateOf(false) }
    var savedQuery by rememberSaveable { mutableStateOf<String?>(null) }
    var savedCity by rememberSaveable { mutableIntStateOf(0) }

    ScreenColumn {
        ScreenBack(onBack)
        ScreenHeading(stringResource(R.string.preview_search))
        Text(stringResource(R.string.discovery_preview_notice), color = MaterialTheme.colorScheme.onSurfaceVariant)
        FormField(stringResource(R.string.search_label), query, { query = it })
        SecondaryAction(stringResource(R.string.search_filters), { showFilters = true })
        PrimaryAction(stringResource(R.string.preview_search), {
            appliedQuery = query.trim()
            appliedCity = city
            searched = true
        }, Modifier.fillMaxWidth())
        savedQuery?.let { saved ->
            SecondaryAction(stringResource(R.string.search_restore), {
                query = saved
                appliedQuery = saved
                city = savedCity
                appliedCity = savedCity
                searched = true
            })
        }
        if (searched) {
            HorizontalDivider()
            Text(stringResource(R.string.search_results), style = MaterialTheme.typography.titleLarge)
            val matches = SampleProfile.entries.filter { profile ->
                val searchable = listOf(stringResource(profile.displayName), stringResource(profile.city), stringResource(profile.work))
                (appliedCity == 0 || appliedCity == profile.city) &&
                    searchable.any { it.contains(appliedQuery, ignoreCase = true) }
            }
            if (matches.isEmpty()) {
                StatusPanel(stringResource(R.string.preview_search_empty), stringResource(R.string.search_no_results_body))
            } else {
                matches.forEach { profile ->
                    ProfileSummary(stringResource(profile.displayName), summary(profile), onOpen = { onOpen(profile) })
                }
            }
            TextButton(onClick = {
                savedQuery = appliedQuery
                savedCity = appliedCity
            }, modifier = Modifier.heightIn(min = Dimensions.TouchTarget)) {
                Text(stringResource(if (savedQuery == appliedQuery && savedCity == appliedCity) R.string.search_saved else R.string.search_save))
            }
        }
    }
    if (showFilters) ActionSheet(stringResource(R.string.search_filters), { showFilters = false }) {
        listOf(0, R.string.sample_pune, R.string.sample_belagavi).forEach { option ->
            FilterChip(
                selected = city == option,
                onClick = { city = option },
                label = { Text(stringResource(if (option == 0) R.string.search_any_city else option)) },
                modifier = Modifier.heightIn(min = Dimensions.TouchTarget),
            )
        }
        PrimaryAction(stringResource(R.string.done), { showFilters = false })
    }
}

@Composable
private fun summary(profile: SampleProfile): String = pluralStringResource(
    R.plurals.discovery_summary, profile.age, profile.age, stringResource(profile.city), stringResource(profile.work),
)
