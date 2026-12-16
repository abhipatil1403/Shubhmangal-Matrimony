package com.shubhmangalmatrimony.app.feature.member

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Checkbox
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.BrandIcon
import com.shubhmangalmatrimony.app.core.design.FormField
import com.shubhmangalmatrimony.app.core.design.PrimaryAction
import com.shubhmangalmatrimony.app.core.design.ScreenHeading
import com.shubhmangalmatrimony.app.core.design.SecondaryAction
import com.shubhmangalmatrimony.app.core.design.SettingsRow
import com.shubhmangalmatrimony.app.core.design.StatusPanel
import com.shubhmangalmatrimony.app.data.auth.MemberCommunityDeclaration
import com.shubhmangalmatrimony.app.data.auth.MemberPolicy
import com.shubhmangalmatrimony.app.data.auth.MemberPrivacy
import com.shubhmangalmatrimony.app.data.auth.MemberSubmission
import com.shubhmangalmatrimony.app.data.auth.OnboardingBasics
import com.shubhmangalmatrimony.app.data.auth.OnboardingCatalog
import java.security.MessageDigest

@Composable
internal fun SubmissionOverview(submission: MemberSubmission, declaration: MemberCommunityDeclaration?, busy: Boolean, model: MemberViewModel) {
    if (submission.status == "submitted") {
        StatusPanel(stringResource(R.string.member_submitted), stringResource(R.string.member_submitted_detail))
        return
    }
    ScreenHeading(stringResource(R.string.member_profile_setup))
    SecondaryAction(stringResource(R.string.member_setup_basics), { model.navigate(MemberPage.SetupBasics) }, Modifier.fillMaxWidth())
    SettingsRow(stringResource(R.string.member_declaration), BrandIcon.Shield, stringResource(
        if (declaration?.declared == true) R.string.member_declaration_done else R.string.member_declaration_confirm,
    )) { model.navigate(MemberPage.SetupDeclaration) }
    SecondaryAction(stringResource(R.string.member_setup_privacy), { model.navigate(MemberPage.SetupPrivacy) }, Modifier.fillMaxWidth())
    if (model.photosAvailable) {
        SecondaryAction(stringResource(R.string.member_photos), model::openPhotos, Modifier.fillMaxWidth())
    }
    Text(stringResource(R.string.member_setup_consent))
    val readable = submission.policiesAvailable && submission.policies.all { it.fixtureDocument() != null }
    if (readable) {
        submission.policies.forEach { policy ->
            val title = stringResource(if (policy.type == "privacy") R.string.member_policy_privacy else R.string.member_policy_terms)
            SettingsRow(stringResource(R.string.member_policy_title, title, policy.version), BrandIcon.Lock,
                stringResource(if (policy.accepted) R.string.member_policy_accepted else R.string.member_policy_review)) {
                model.readPolicy(policy)
            }
        }
    } else {
        Text(stringResource(R.string.member_policy_unavailable))
    }
    val detailsReady = submission.basicsComplete && readable && submission.policies.all { it.accepted }
    if (!detailsReady && readable) Text(stringResource(R.string.member_setup_incomplete))
    PrimaryAction(stringResource(R.string.member_submit_profile), model::submitProfile, Modifier.fillMaxWidth(),
        enabled = detailsReady && declaration?.declared == true, loading = busy)
}

@Composable
internal fun DeclarationForm(declaration: MemberCommunityDeclaration, busy: Boolean, onConfirm: () -> Unit) {
    ScreenHeading(stringResource(R.string.member_declaration))
    Text(stringResource(R.string.member_declaration_text))
    if (declaration.declared) Text(stringResource(R.string.member_declaration_done))
    else PrimaryAction(stringResource(R.string.member_declaration_confirm), onConfirm, Modifier.fillMaxWidth(), loading = busy)
}

@Composable
internal fun PolicyDocument(policy: MemberPolicy, busy: Boolean, onAccept: () -> Unit) {
    val title = stringResource(if (policy.type == "privacy") R.string.member_policy_privacy else R.string.member_policy_terms)
    ScreenHeading(stringResource(R.string.member_policy_title, title, policy.version))
    val document = policy.fixtureDocument()
    if (document == null) {
        Text(stringResource(R.string.member_policy_unavailable))
    } else {
        Text(document)
        if (policy.accepted) Text(stringResource(R.string.member_policy_accepted))
        else PrimaryAction(stringResource(R.string.member_policy_accept), onAccept, Modifier.fillMaxWidth(), loading = busy)
    }
}

internal fun MemberPolicy.fixtureDocument(): String? {
    val text = when (reference) {
        "fixture://onboarding/privacy-v1" -> "Synthetic privacy document for isolated testing only."
        "fixture://onboarding/terms-v1" -> "Synthetic terms document for isolated testing only."
        else -> return null
    }
    val expected = MessageDigest.getInstance("SHA-256").digest(text.encodeToByteArray())
        .joinToString("") { "%02x".format(it) }
    return text.takeIf { version == "local-v1" && reference == "fixture://onboarding/$type-v1" && hash == expected }
}

@Composable
internal fun BasicsForm(
    initial: OnboardingBasics,
    catalog: OnboardingCatalog?,
    searched: Boolean,
    busy: Boolean,
    onSearch: (String) -> Unit,
    onSave: (OnboardingBasics) -> Unit,
) {
    var data by remember(initial) { mutableStateOf(initial) }
    var cityQuery by remember { mutableStateOf("") }
    var height by remember(initial) { mutableStateOf(initial.height?.toString().orEmpty()) }
    val heightValue = height.toIntOrNull()
    ScreenHeading(stringResource(R.string.member_setup_basics))
    ChoiceGroup(R.string.member_gender, listOf("male" to R.string.member_gender_male,
        "female" to R.string.member_gender_female), data.gender, busy) { data = data.copy(gender = it) }
    ChoiceGroup(R.string.member_marital, listOf("never_married" to R.string.member_never_married,
        "divorced" to R.string.member_divorced, "widowed" to R.string.member_widowed,
        "separated" to R.string.member_separated), data.maritalStatus, busy) { data = data.copy(maritalStatus = it) }
    Text(stringResource(R.string.member_language))
    catalog?.languages?.forEach { language ->
        RadioRow(language.name, data.language?.id == language.id, busy) { data = data.copy(language = language) }
    }
    Text(stringResource(R.string.member_city))
    data.city?.let { Text(it.name) }
    FormField(stringResource(R.string.member_find_city), cityQuery, { cityQuery = it.take(80) })
    PrimaryAction(stringResource(R.string.member_search), { onSearch(cityQuery.trim()) },
        enabled = cityQuery.trim().length >= 2 && !busy)
    if (searched && catalog?.cities.isNullOrEmpty()) Text(stringResource(R.string.member_city_empty))
    catalog?.cities?.forEach { city ->
        RadioRow(listOfNotNull(city.name, city.location).joinToString(" · "), data.city?.id == city.id, busy) {
            data = data.copy(city = city)
        }
    }
    FormField(stringResource(R.string.member_height), height, { height = it.filter(Char::isDigit).take(3) },
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number))
    PrimaryAction(stringResource(R.string.member_save_basics), { onSave(data.copy(height = heightValue)) },
        Modifier.fillMaxWidth(), loading = busy, enabled = data.gender != null && data.maritalStatus != null &&
            data.language != null && data.city != null && (height.isBlank() || (heightValue != null && heightValue in 50..300)))
}

@Composable
internal fun PrivacyForm(initial: MemberPrivacy, busy: Boolean, onSave: (MemberPrivacy) -> Unit) {
    var data by remember(initial) { mutableStateOf(initial) }
    ScreenHeading(stringResource(R.string.member_setup_privacy))
    PrivacyToggle(R.string.member_discoverable, data.discoverable, busy) {
        data = data.copy(discoverable = it)
    }
    ChoiceGroup(R.string.member_photo_visibility, listOf("eligible" to R.string.member_photo_eligible,
        "connections" to R.string.member_photo_connections, "approved_requests" to R.string.member_photo_requests),
        data.photoVisibility, busy) { data = data.copy(photoVisibility = it) }
    PrivacyToggle(R.string.member_income_visible, data.incomeVisible, busy) {
        data = data.copy(incomeVisible = it)
    }
    PrivacyToggle(R.string.member_family_visible, data.familyVisible, busy) {
        data = data.copy(familyVisible = it)
    }
    PrivacyToggle(R.string.member_activity_visible, data.activityVisible, busy) {
        data = data.copy(activityVisible = it)
    }
    PrimaryAction(stringResource(R.string.member_save_privacy), { onSave(data) }, Modifier.fillMaxWidth(), loading = busy)
}

@Composable
private fun ChoiceGroup(@StringRes title: Int, choices: List<Pair<String, Int>>, selected: String?, busy: Boolean,
                        select: (String) -> Unit) {
    Text(stringResource(title))
    Column(Modifier.selectableGroup()) {
        choices.forEach { (value, label) ->
            RadioRow(stringResource(label), value == selected, busy) { select(value) }
        }
    }
}

@Composable
private fun RadioRow(label: String, selected: Boolean, busy: Boolean, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).selectable(
        selected = selected, enabled = !busy, role = Role.RadioButton, onClick = onClick,
    ),
        verticalAlignment = Alignment.CenterVertically) {
        RadioButton(selected, onClick = null, enabled = !busy)
        Text(label)
    }
}

@Composable
private fun PrivacyToggle(@StringRes label: Int, checked: Boolean, busy: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).toggleable(
        value = checked, enabled = !busy, role = Role.Checkbox, onValueChange = onChange,
    ),
        verticalAlignment = Alignment.CenterVertically) {
        Checkbox(checked, onCheckedChange = null, enabled = !busy)
        Text(stringResource(label))
    }
}
