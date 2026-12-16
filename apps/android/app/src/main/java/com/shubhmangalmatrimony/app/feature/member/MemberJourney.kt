package com.shubhmangalmatrimony.app.feature.member

import android.app.DatePickerDialog
import android.util.Patterns
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.autofill.ContentType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentType
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*
import com.shubhmangalmatrimony.app.core.settings.ThemeMode
import com.shubhmangalmatrimony.app.data.auth.MemberDraft
import com.shubhmangalmatrimony.app.feature.welcome.BrandWordmark
import com.shubhmangalmatrimony.app.feature.welcome.WelcomeScreen
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@Composable
internal fun MemberJourney(model: MemberViewModel, theme: ThemeMode, onThemeSelected: (ThemeMode) -> Unit) {
    val state by model.state.collectAsStateWithLifecycle()
    val goBack = {
        model.navigate(when (state.page) {
            MemberPage.EditDraft, MemberPage.Setup, MemberPage.Discover, MemberPage.Interests, MemberPage.Connections -> MemberPage.Drafts
            MemberPage.SetupBasics, MemberPage.SetupDeclaration, MemberPage.SetupPrivacy, MemberPage.SetupPolicy, MemberPage.SetupPhotos -> MemberPage.Setup
            MemberPage.SignUp, MemberPage.Recover, MemberPage.ConfirmLink,
            MemberPage.RecoveryLink, MemberPage.NewPassword -> MemberPage.SignIn
            else -> MemberPage.Welcome
        })
    }
    BackHandler(state.busy || state.page !in setOf(MemberPage.Welcome, MemberPage.Drafts, MemberPage.Restore)) {
        if (!state.busy) {
            if (state.page == MemberPage.Conversation) model.openConnections() else goBack()
        }
    }
    if (state.page == MemberPage.Welcome) {
        WelcomeScreen(theme, onThemeSelected, { model.navigate(MemberPage.SignUp) }, { model.navigate(MemberPage.SignIn) })
        return
    }
    if (state.page == MemberPage.Conversation) {
        Conversation(state, model)
        return
    }

    key(state.page, state.editing?.id) {
        ScreenColumn(modifier = Modifier.imePadding()) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                if (state.page !in setOf(MemberPage.Drafts, MemberPage.Restore)) {
                    GlyphButton(BrandIcon.Back, stringResource(R.string.ui_back), goBack, enabled = !state.busy)
                }
                Spacer(Modifier.weight(1f))
                BrandWordmark(Modifier.width(118.dp))
            }
            state.message?.let {
                Text(stringResource(it), Modifier.semantics { liveRegion = LiveRegionMode.Polite })
            }
            when (state.page) {
                MemberPage.Restore -> {
                    if (state.busy) StatusPanel(stringResource(R.string.member_restoring), "", loading = true)
                    else PrimaryAction(stringResource(R.string.member_retry_action), model::restore)
                }
                MemberPage.SignIn, MemberPage.SignUp, MemberPage.Recover, MemberPage.NewPassword ->
                    Credentials(state, model)
                MemberPage.ConfirmLink, MemberPage.RecoveryLink -> EmailLink(state, model)
                MemberPage.Restricted -> {
                    IconTile(BrandIcon.Lock)
                    StatusPanel(stringResource(R.string.member_restricted), stringResource(R.string.member_restricted_detail))
                    SecondaryAction(stringResource(R.string.welcome_sign_in), { model.navigate(MemberPage.SignIn) })
                }
                MemberPage.Drafts -> {
                    ScreenHeading(stringResource(R.string.member_drafts))
                    val outcome = state.outcome
                    when (outcome?.status) {
                        "submitted" -> StatusPanel(stringResource(R.string.member_submitted), stringResource(R.string.member_submitted_detail))
                        "under_review" -> StatusPanel(stringResource(R.string.member_under_review), stringResource(R.string.member_submitted_detail))
                        "active" -> {
                            StatusPanel(stringResource(R.string.member_profile_active), stringResource(R.string.member_profile_active_detail))
                            if (model.photosAvailable) {
                                PrimaryAction(stringResource(R.string.member_discover), { model.discover() },
                                    Modifier.fillMaxWidth(), loading = state.busy)
                                SecondaryAction(stringResource(R.string.member_interests), model::openInterests, Modifier.fillMaxWidth())
                                SecondaryAction(stringResource(R.string.member_connections), model::openConnections, Modifier.fillMaxWidth())
                            }
                        }
                        "correction_required" -> {
                            val detail = when (outcome.reason) {
                                "profile_photograph" -> R.string.member_correction_photograph
                                "policy_consent" -> R.string.member_correction_consent
                                else -> R.string.member_correction_information
                            }
                            StatusPanel(stringResource(R.string.member_correction), stringResource(detail))
                        }
                    }
                    if (state.drafts.isEmpty()) {
                        if (outcome == null) {
                            IconTile(BrandIcon.Profile)
                            StatusPanel(stringResource(R.string.member_no_draft), stringResource(R.string.member_draft_summary))
                            PrimaryAction(stringResource(R.string.welcome_create), { model.edit(null) },
                                Modifier.fillMaxWidth(), enabled = !state.busy)
                        }
                    } else {
                        state.drafts.forEach { draft ->
                            SettingsRow(draft.name, BrandIcon.Profile, stringResource(
                                if (draft.status == "correction_required") R.string.member_correction else R.string.member_draft_status,
                            )) { model.edit(draft) }
                        }
                    }
                    TextButton(model::reloadDrafts, enabled = !state.busy) { Text(stringResource(R.string.member_reload)) }
                    TextButton(model::signOut, enabled = !state.busy) { Text(stringResource(R.string.member_sign_out)) }
                    if (state.busy) LinearProgressIndicator(Modifier.fillMaxWidth())
                }
                MemberPage.EditDraft -> {
                    DraftEditor(state.editing, state.busy, model::save)
                    if (state.editing != null) SecondaryAction(stringResource(R.string.member_continue_setup), model::openSetup,
                        Modifier.fillMaxWidth())
                }
                MemberPage.Setup -> state.submission?.let { SubmissionOverview(it, state.declaration, state.busy, model) }
                MemberPage.SetupBasics -> state.submission?.let {
                    BasicsForm(it.basics, state.catalog, state.searched, state.busy, model::searchCities, model::saveBasics)
                }
                MemberPage.SetupDeclaration -> state.declaration?.let { DeclarationForm(it, state.busy, model::recordDeclaration) }
                MemberPage.SetupPrivacy -> state.submission?.let { PrivacyForm(it.privacy, state.busy, model::savePrivacy) }
                MemberPage.SetupPolicy -> state.policy?.let { PolicyDocument(it, state.busy, model::acceptPolicy) }
                MemberPage.SetupPhotos -> PhotoSetup(state, model)
                MemberPage.Discover -> DiscoverProfiles(state, model)
                MemberPage.Interests -> Interests(state, model)
                MemberPage.Connections -> Connections(state, model)
                MemberPage.Welcome, MemberPage.Conversation -> Unit
            }
        }
    }
}

@Composable
private fun DiscoverProfiles(state: MemberUiState, model: MemberViewModel) {
    ScreenHeading(stringResource(R.string.member_discover))
    if (state.discoverProfiles.isEmpty()) {
        StatusPanel(stringResource(R.string.member_discover_empty), stringResource(R.string.member_discover_empty_detail))
    } else {
        state.discoverProfiles.forEach { profile ->
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Spacing.XSmall)) {
                Text(profile.name, style = MaterialTheme.typography.titleLarge)
                Text(listOfNotNull(stringResource(R.string.member_discover_age, profile.age), profile.city).joinToString(" · "),
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                val sent = state.interests.any { it.direction == "sent" && it.profileId == profile.id && it.status in setOf("pending", "accepted") }
                if (sent) {
                    Text(stringResource(R.string.member_interest_sent), color = MaterialTheme.colorScheme.onSurfaceVariant)
                } else {
                    TextButton({ model.sendInterest(profile) }, enabled = !state.busy) { Text(stringResource(R.string.member_interest_send)) }
                }
            }
            HorizontalDivider()
        }
    }
    if (state.discoverCursor != null) {
        PrimaryAction(stringResource(R.string.member_discover_more), { model.discover(reload = false) }, Modifier.fillMaxWidth(),
            loading = state.busy)
    }
    TextButton({ model.discover() }, enabled = !state.busy) { Text(stringResource(R.string.member_discover_reload)) }
}

@Composable
private fun Credentials(state: MemberUiState, model: MemberViewModel) {
    val page = state.page
    val needEmail = page != MemberPage.NewPassword
    val needPassword = page != MemberPage.Recover
    val newPassword = page == MemberPage.SignUp || page == MemberPage.NewPassword
    val action = when (page) {
        MemberPage.SignUp -> R.string.member_register
        MemberPage.Recover -> R.string.member_request_recovery
        MemberPage.NewPassword -> R.string.member_replace_password
        else -> R.string.welcome_sign_in
    }
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var visible by remember { mutableStateOf(false) }
    var attempted by remember { mutableStateOf(false) }
    val keyboard = LocalSoftwareKeyboardController.current
    val validEmail = !needEmail || (Patterns.EMAIL_ADDRESS.matcher(email.trim()).matches() &&
        email.trim().substringAfterLast('@').equals("example.test", ignoreCase = true))
    val validPassword = !needPassword || if (newPassword) password.codePointCount(0, password.length) >= 12 else password.isNotEmpty()

    ScreenHeading(stringResource(action))
    if (needEmail) {
        FormField(
            stringResource(R.string.member_email), email, { email = it },
            modifier = Modifier.semantics { contentType = ContentType.EmailAddress },
            errorText = if (attempted && !validEmail) stringResource(R.string.member_test_email) else null,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email),
            leadingIcon = BrandIcon.Mail,
        )
    }
    if (needPassword) {
        FormField(
            stringResource(R.string.member_password), password, { password = it },
            modifier = Modifier.semantics { contentType = if (newPassword) ContentType.NewPassword else ContentType.Password },
            supportingText = if (newPassword) stringResource(R.string.member_password_rule) else null,
            errorText = if (attempted && !validPassword) stringResource(
                if (newPassword) R.string.member_password_rule else R.string.member_password_required,
            ) else null,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
            visualTransformation = if (visible) VisualTransformation.None else PasswordVisualTransformation(),
            trailingIcon = { GlyphButton(if (visible) BrandIcon.Hide else BrandIcon.Eye,
                stringResource(if (visible) R.string.member_hide else R.string.member_show), { visible = !visible }) },
        )
    }

    PrimaryAction(stringResource(action), {
        attempted = true
        if (validEmail && validPassword) {
            keyboard?.hide()
            when (page) {
                MemberPage.SignIn -> model.signIn(email, password)
                MemberPage.SignUp -> model.requestEmail(email, password)
                MemberPage.Recover -> model.requestEmail(email, null)
                MemberPage.NewPassword -> model.resetPassword(password)
                else -> Unit
            }
        }
    }, Modifier.fillMaxWidth(), loading = state.busy)
    if (page == MemberPage.SignIn) {
        TextButton({ model.navigate(MemberPage.Recover) }, enabled = !state.busy) { Text(stringResource(R.string.member_forgot)) }
        TextButton({ model.navigate(MemberPage.SignUp) }, enabled = !state.busy) { Text(stringResource(R.string.member_register)) }
    }
}

@Composable
private fun EmailLink(state: MemberUiState, model: MemberViewModel) {
    var link by remember { mutableStateOf("") }
    IconTile(BrandIcon.Mail)
    ScreenHeading(stringResource(
        if (state.page == MemberPage.ConfirmLink) R.string.member_confirm_email else R.string.member_recovery_email,
    ))
    Text(stringResource(R.string.member_mailpit_link))
    FormField(stringResource(R.string.member_link_label), link, { link = it.take(2_048) },
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, autoCorrectEnabled = false),
        visualTransformation = PasswordVisualTransformation())
    PrimaryAction(stringResource(R.string.member_open_link), { model.submitLink(link) },
        Modifier.fillMaxWidth(), enabled = link.isNotBlank(), loading = state.busy)
}

@Composable
private fun DraftEditor(draft: MemberDraft?, busy: Boolean, onSave: (String, LocalDate, String) -> Unit) {
    var name by remember { mutableStateOf(draft?.name.orEmpty()) }
    var date by remember { mutableStateOf(draft?.birthDate) }
    var about by remember { mutableStateOf(draft?.about.orEmpty()) }
    var attempted by remember { mutableStateOf(false) }
    val adultCutoff = LocalDate.now().minusYears(18)
    val birthDate = date
    val invalidDate = birthDate == null || birthDate.isAfter(adultCutoff) || birthDate.year < 1900
    val context = LocalContext.current
    val configuration = LocalConfiguration.current
    val dateLabel = date?.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(configuration.locales[0]))
    ScreenHeading(stringResource(if (draft == null) R.string.welcome_create else R.string.member_edit_draft))
    FormField(stringResource(R.string.member_display_name), name, { name = it.take(100) },
        errorText = if (attempted && name.isBlank()) stringResource(R.string.member_name_required) else null)
    if (draft == null) {
        SettingsRow(stringResource(R.string.member_birth_date), BrandIcon.Profile, dateLabel) {
            if (!busy) {
                val initial = date ?: adultCutoff.minusYears(6)
                DatePickerDialog(context, { _, year, month, day ->
                    date = LocalDate.of(year, month + 1, day)
                }, initial.year, initial.monthValue - 1, initial.dayOfMonth).apply {
                    datePicker.maxDate = adultCutoff.atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()
                    show()
                }
            }
        }
    } else {
        Text(stringResource(R.string.member_birth_date) + " · " + dateLabel.orEmpty())
    }
    if (attempted && invalidDate) Text(stringResource(R.string.member_adult_required), color = MaterialTheme.colorScheme.error)
    FormField(stringResource(R.string.member_about), about, { about = it.take(2_000) }, singleLine = false)
    PrimaryAction(stringResource(R.string.member_save_draft), {
        attempted = true
        val enteredDate = date
        if (name.isNotBlank() && enteredDate != null && !invalidDate) onSave(name, enteredDate, about)
    }, Modifier.fillMaxWidth(), loading = busy)
}
