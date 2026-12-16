package com.shubhmangalmatrimony.app.preview

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*
import com.shubhmangalmatrimony.app.feature.welcome.BrandWordmark

internal enum class SampleProfile(
    @param:StringRes val displayName: Int,
    val age: Int,
    @param:StringRes val city: Int,
    @param:StringRes val work: Int,
    @param:StringRes val introduction: Int,
    @param:DrawableRes val portrait: Int? = null,
) {
    Anagha(
        R.string.sample_anagha, 29, R.string.sample_pune, R.string.sample_architect,
        R.string.sample_architect_intro, R.drawable.anagha_preview,
    ),
    Nikhil(
        R.string.sample_nikhil, 31, R.string.sample_belagavi, R.string.sample_teacher,
        R.string.sample_teacher_intro, R.drawable.nikhil_preview,
    ),
}

internal enum class DiscoverShelf(@param:StringRes val title: Int) {
    Recommended(R.string.discovery_recommended),
    Recent(R.string.discovery_recent),
    New(R.string.discovery_new),
    Shortlist(R.string.discovery_shortlisted),
}

@Composable
internal fun MemberTitle(title: String, actions: @Composable RowScope.() -> Unit = {}) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        ScreenHeading(title, Modifier.weight(1f))
        actions()
    }
}

@Composable
internal fun DiscoverHome(
    shortlist: List<String>,
    blocked: List<String>,
    onSearch: () -> Unit,
    onShelf: (DiscoverShelf) -> Unit,
    onOpen: (SampleProfile) -> Unit,
    onSave: (SampleProfile) -> Unit,
) {
    ScreenColumn {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            BrandWordmark(Modifier.width(122.dp))
            Spacer(Modifier.weight(1f))
            GlyphButton(BrandIcon.Bookmark, stringResource(R.string.discovery_shortlisted), { onShelf(DiscoverShelf.Shortlist) })
            GlyphButton(BrandIcon.Search, stringResource(R.string.preview_search), onSearch)
        }
        ScreenHeading(stringResource(R.string.preview_discover))
        Text(stringResource(R.string.discovery_preview_notice), color = MaterialTheme.colorScheme.onSurfaceVariant)
        Image(
            painterResource(R.drawable.discover_meaningful_connections),
            contentDescription = null,
            modifier = Modifier.fillMaxWidth().aspectRatio(3f).clip(MaterialTheme.shapes.medium),
        )
        Text(stringResource(R.string.discovery_recommended), style = MaterialTheme.typography.titleLarge)
        val profiles = SampleProfile.entries.filter { it.name !in blocked }
        if (profiles.isEmpty()) {
            IconTile(BrandIcon.Discover)
            StatusPanel(stringResource(R.string.member_empty_discover), stringResource(R.string.member_unavailable_body))
        } else ProfileGrid(profiles, shortlist, onOpen, onSave)
        SettingsRow(stringResource(R.string.discovery_new), BrandIcon.People) { onShelf(DiscoverShelf.New) }
        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
        SettingsRow(stringResource(R.string.discovery_recent), BrandIcon.Discover) { onShelf(DiscoverShelf.Recent) }
        TextButton({ onShelf(DiscoverShelf.Recommended) }) { Text(stringResource(R.string.discovery_view_all)) }
    }
}

@Composable
internal fun DiscoverShelfScreen(
    shelf: DiscoverShelf,
    shortlist: List<String>,
    blocked: List<String>,
    onBack: () -> Unit,
    onOpen: (SampleProfile) -> Unit,
    onSave: (SampleProfile) -> Unit,
) {
    val profiles = when (shelf) {
        DiscoverShelf.Recommended -> SampleProfile.entries
        DiscoverShelf.Recent -> listOf(SampleProfile.Nikhil)
        DiscoverShelf.New -> listOf(SampleProfile.Anagha)
        DiscoverShelf.Shortlist -> SampleProfile.entries.filter { it.name in shortlist }
    }.filter { it.name !in blocked }
    ScreenColumn {
        ScreenBack(onBack)
        ScreenHeading(stringResource(shelf.title))
        Text(stringResource(R.string.discovery_preview_notice), color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (profiles.isEmpty()) {
            IconTile(BrandIcon.Bookmark)
            StatusPanel(stringResource(R.string.discovery_no_saved), stringResource(R.string.discovery_no_saved_body))
        } else ProfileGrid(profiles, shortlist, onOpen, onSave)
    }
}

@Composable
private fun ProfileGrid(
    profiles: List<SampleProfile>,
    shortlist: List<String>,
    onOpen: (SampleProfile) -> Unit,
    onSave: (SampleProfile) -> Unit,
) {
    val columns = if (LocalDensity.current.fontScale > 1.3f) 1 else 2
    profiles.chunked(columns).forEach { group ->
        Row(
            Modifier.fillMaxWidth().height(IntrinsicSize.Min),
            horizontalArrangement = Arrangement.spacedBy(Spacing.Small),
        ) {
            group.forEach { profile ->
                val saved = profile.name in shortlist
                Surface(
                    Modifier.weight(1f).fillMaxHeight(), shape = MaterialTheme.shapes.medium,
                    border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
                    color = MaterialTheme.colorScheme.surfaceContainerLow,
                ) {
                    Column {
                        Box {
                            Surface(onClick = { onOpen(profile) }) {
                                MemberPortrait(profile, Modifier.fillMaxWidth().aspectRatio(0.8f))
                            }
                            Surface(Modifier.align(Alignment.TopEnd).padding(4.dp), shape = MaterialTheme.shapes.small) {
                                IconToggleButton(saved, { onSave(profile) }, modifier = Modifier.size(Dimensions.TouchTarget)) {
                                    BrandGlyph(
                                        BrandIcon.Bookmark, Modifier.size(20.dp),
                                        stringResource(if (saved) R.string.discovery_remove_shortlist else R.string.discovery_add_shortlist),
                                        tint = if (saved) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                            }
                        }
                        Surface(onClick = { onOpen(profile) }, color = MaterialTheme.colorScheme.surfaceContainerLow) {
                            Column(
                                Modifier.fillMaxWidth().heightIn(min = Dimensions.TouchTarget).padding(10.dp),
                                verticalArrangement = Arrangement.spacedBy(3.dp),
                            ) {
                                Text(stringResource(profile.displayName), style = MaterialTheme.typography.titleLarge)
                                Text(summary(profile), style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                }
            }
            repeat(columns - group.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

@Composable
internal fun SampleMemberAvatar(profile: SampleProfile) {
    MemberPortrait(profile, Modifier.size(40.dp).clip(CircleShape), decorative = true)
}

@Composable
private fun MemberPortrait(profile: SampleProfile, modifier: Modifier, decorative: Boolean = false) {
    val portrait = profile.portrait
    if (portrait != null) {
        Image(
            painterResource(portrait),
            contentDescription = if (decorative) null else stringResource(profile.displayName),
            modifier = modifier,
            alignment = Alignment.TopCenter,
            contentScale = ContentScale.Crop,
        )
    } else {
        Surface(modifier, color = MaterialTheme.colorScheme.primaryContainer) {
            Column(
                Modifier.padding(Spacing.Small), horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterVertically),
            ) {
                BrandGlyph(BrandIcon.Profile, Modifier.size(38.dp), tint = MaterialTheme.colorScheme.onPrimaryContainer)
                if (!decorative) Text(
                    stringResource(R.string.member_photo_unavailable),
                    textAlign = TextAlign.Center, style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onPrimaryContainer,
                )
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
    interestSent: Boolean,
    onInterest: (() -> Unit)?,
    onSafety: (() -> Unit)?,
) {
    var showExplanation by rememberSaveable { mutableStateOf(false) }
    var showPhotos by rememberSaveable { mutableStateOf(false) }
    ScreenColumn {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            ScreenBack(onBack)
            Spacer(Modifier.weight(1f))
            if (onSafety != null) GlyphButton(BrandIcon.More, stringResource(R.string.safety_title), onSafety)
        }
        Surface(onClick = { showPhotos = true }, shape = MaterialTheme.shapes.medium) {
            Box {
                MemberPortrait(profile, Modifier.fillMaxWidth().aspectRatio(1.12f))
                Surface(Modifier.align(Alignment.BottomEnd).padding(8.dp), shape = MaterialTheme.shapes.small) {
                    BrandGlyph(BrandIcon.Photo, Modifier.padding(8.dp).size(20.dp))
                }
            }
        }
        Text(stringResource(R.string.discovery_sample_label), style = MaterialTheme.typography.labelMedium,
            color = MaterialTheme.colorScheme.primary)
        ScreenHeading(stringResource(profile.displayName))
        Text(summary(profile), color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (onInterest != null && !interestSent) {
            PrimaryAction(stringResource(R.string.member_send_interest), onInterest, Modifier.fillMaxWidth(), icon = BrandIcon.Heart)
        }
        if (interestSent) Text(stringResource(R.string.member_interest_sent), color = MaterialTheme.colorScheme.primary)
        TextButton(onShortlist, Modifier.heightIn(min = Dimensions.TouchTarget)) {
            BrandGlyph(BrandIcon.Bookmark, Modifier.size(18.dp))
            Spacer(Modifier.width(8.dp))
            Text(stringResource(if (shortlisted) R.string.discovery_remove_shortlist else R.string.discovery_add_shortlist))
        }
        HorizontalDivider()
        Text(stringResource(R.string.discovery_about), style = MaterialTheme.typography.titleLarge)
        Text(stringResource(profile.introduction), style = MaterialTheme.typography.bodyLarge)
        HorizontalDivider()
        FactRow(BrandIcon.Pin, stringResource(R.string.onboarding_current_city), stringResource(profile.city))
        FactRow(BrandIcon.Work, stringResource(R.string.onboarding_career), stringResource(profile.work))
        HorizontalDivider()
        Text(stringResource(R.string.member_background), style = MaterialTheme.typography.titleLarge)
        FactRow(BrandIcon.People, stringResource(R.string.onboarding_community), stringResource(R.string.member_sample_community))
        FactRow(BrandIcon.Lock, stringResource(R.string.member_private_fields), stringResource(R.string.member_private_fields_body))
        TextButton({ showExplanation = true }) { Text(stringResource(R.string.discovery_explanation)) }
    }
    if (showPhotos) ActionSheet(stringResource(R.string.member_photos), { showPhotos = false }) {
        MemberPortrait(profile, Modifier.widthIn(max = 280.dp).fillMaxWidth().aspectRatio(0.8f))
    }
    if (showExplanation) ActionSheet(stringResource(R.string.discovery_explanation), { showExplanation = false }) {
        Text(stringResource(R.string.discovery_explanation_body))
        TextButton({ showExplanation = false }) { Text(stringResource(R.string.done)) }
    }
}

@Composable
private fun FactRow(icon: BrandIcon, label: String, value: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
        IconTile(icon)
        Column {
            Text(label, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(value, style = MaterialTheme.typography.bodyLarge)
        }
    }
}

@Composable
internal fun SearchPreview(
    shortlist: List<String>,
    blocked: List<String>,
    onOpen: (SampleProfile) -> Unit,
    onSave: (SampleProfile) -> Unit,
) {
    var query by rememberSaveable { mutableStateOf("") }
    var appliedQuery by rememberSaveable { mutableStateOf("") }
    var city by rememberSaveable { mutableIntStateOf(0) }
    var appliedCity by rememberSaveable { mutableIntStateOf(0) }
    var showFilters by rememberSaveable { mutableStateOf(false) }
    var searched by rememberSaveable { mutableStateOf(false) }
    var savedQuery by rememberSaveable { mutableStateOf<String?>(null) }
    var savedCity by rememberSaveable { mutableIntStateOf(0) }
    fun applySearch() {
        appliedQuery = query.trim()
        appliedCity = city
        searched = true
    }

    ScreenColumn {
        MemberTitle(stringResource(R.string.preview_search)) {
            IconButton(onClick = { showFilters = true }, modifier = Modifier.size(Dimensions.TouchTarget)) {
                BadgedBox(badge = { if (city != 0) Badge { Text(stringResource(R.string.search_single_filter)) } }) {
                    BrandGlyph(BrandIcon.Filter, Modifier.size(22.dp),
                        stringResource(R.string.search_filter_count, if (city == 0) 0 else 1))
                }
            }
        }
        Text(stringResource(R.string.discovery_preview_notice), color = MaterialTheme.colorScheme.onSurfaceVariant)
        FormField(
            stringResource(R.string.search_label), query, { query = it },
            leadingIcon = BrandIcon.Search,
            trailingIcon = { GlyphButton(BrandIcon.Forward, stringResource(R.string.preview_search), ::applySearch) },
        )
        if (city != 0) FilterChip(true, { city = 0; applySearch() }, label = { Text(stringResource(city)) },
            trailingIcon = { Text("×") }, modifier = Modifier.heightIn(min = Dimensions.TouchTarget))
        savedQuery?.let { saved ->
            SettingsRow(stringResource(R.string.search_restore), BrandIcon.Bookmark) {
                query = saved
                city = savedCity
                applySearch()
            }
        }
        if (searched) {
            HorizontalDivider()
            Text(stringResource(R.string.search_results), style = MaterialTheme.typography.titleLarge)
            val matches = SampleProfile.entries.filter { profile ->
                val searchable = listOf(stringResource(profile.displayName), stringResource(profile.city), stringResource(profile.work))
                profile.name !in blocked && (appliedCity == 0 || appliedCity == profile.city) &&
                    searchable.any { it.contains(appliedQuery, ignoreCase = true) }
            }
            if (matches.isEmpty()) {
                IconTile(BrandIcon.Search)
                StatusPanel(stringResource(R.string.preview_search_empty), stringResource(R.string.search_no_results_body))
            } else ProfileGrid(matches, shortlist, onOpen, onSave)
            TextButton({
                savedQuery = appliedQuery
                savedCity = appliedCity
            }) {
                Text(stringResource(if (savedQuery == appliedQuery && savedCity == appliedCity) R.string.search_saved else R.string.search_save))
            }
        }
    }
    if (showFilters) {
        var filterQuery by rememberSaveable { mutableStateOf("") }
        var pendingCity by rememberSaveable { mutableIntStateOf(city) }
        ActionSheet(stringResource(R.string.search_filters), { showFilters = false }) {
            FormField(stringResource(R.string.onboarding_current_city), filterQuery,
                { filterQuery = it }, leadingIcon = BrandIcon.Search)
            listOf(0, R.string.sample_pune, R.string.sample_belagavi).forEach { option ->
                val label = stringResource(if (option == 0) R.string.search_any_city else option)
                if (label.contains(filterQuery.trim(), ignoreCase = true)) {
                    FilterChip(
                        selected = pendingCity == option, onClick = { pendingCity = option }, label = { Text(label) },
                        modifier = Modifier.heightIn(min = Dimensions.TouchTarget),
                    )
                }
            }
            PrimaryAction(stringResource(R.string.done), {
                city = pendingCity
                showFilters = false
                applySearch()
            }, Modifier.fillMaxWidth())
        }
    }
}

@Composable
internal fun summary(profile: SampleProfile): String = pluralStringResource(
    R.plurals.discovery_summary, profile.age, profile.age, stringResource(profile.city), stringResource(profile.work),
)
