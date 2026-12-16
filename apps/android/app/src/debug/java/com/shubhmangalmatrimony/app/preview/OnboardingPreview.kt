package com.shubhmangalmatrimony.app.preview

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.selection.toggleable
import androidx.compose.ui.semantics.Role
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*

private enum class ProfileStep(@param:StringRes val heading: Int, @param:StringRes val guidance: Int) {
    Ownership(R.string.onboarding_ownership, R.string.onboarding_ownership_body),
    Basics(R.string.onboarding_basics, R.string.onboarding_basics_body),
    Background(R.string.onboarding_background, R.string.onboarding_background_body),
    Family(R.string.onboarding_family, R.string.onboarding_family_body),
    Photo(R.string.onboarding_photo, R.string.onboarding_photo_body),
    Preferences(R.string.onboarding_preferences, R.string.onboarding_preferences_body),
    Review(R.string.onboarding_review, R.string.onboarding_review_body),
}

private enum class ReviewStatus(@param:StringRes val title: Int, @param:StringRes val description: Int) {
    Pending(R.string.onboarding_pending, R.string.onboarding_pending_body),
    Correction(R.string.onboarding_correction, R.string.onboarding_correction_body),
    Approved(R.string.onboarding_approved, R.string.onboarding_approved_body),
}

@Composable
internal fun OnboardingPreview(onExit: () -> Unit) {
    var stepIndex by remember { mutableIntStateOf(0) }
    var status by remember { mutableStateOf<ReviewStatus?>(null) }
    var showStatuses by remember { mutableStateOf(false) }
    var ownsProfile by remember { mutableStateOf(false) }
    var consent by remember { mutableStateOf(false) }
    var consentAttempted by remember { mutableStateOf(false) }
    var discoverable by remember { mutableStateOf(false) }
    var photoSelected by remember { mutableStateOf(false) }
    val pickPhoto = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) photoSelected = true
    }
    val answers = remember { mutableStateMapOf<Int, String>() }
    val step = ProfileStep.entries[stepIndex]

    fun back() {
        when {
            status != null -> status = null
            stepIndex > 0 -> stepIndex--
            else -> onExit()
        }
    }
    BackHandler(enabled = status != null || stepIndex > 0) { back() }

    key(stepIndex, status) {
        ScreenColumn {
            ScreenBack(::back)
            val activeStatus = status
            if (activeStatus != null) {
                val needsCorrection = activeStatus == ReviewStatus.Correction
                StatusPanel(
                    stringResource(activeStatus.title),
                    stringResource(activeStatus.description),
                    actionLabel = stringResource(if (needsCorrection) R.string.onboarding_edit else R.string.done),
                    onAction = {
                        if (needsCorrection) {
                            status = null
                            stepIndex = ProfileStep.Basics.ordinal
                        } else {
                            onExit()
                        }
                    },
                )
                SecondaryAction(stringResource(R.string.onboarding_preview_status), { showStatuses = true })
            } else {
                Text(
                    stringResource(R.string.onboarding_progress, stepIndex + 1, ProfileStep.entries.size),
                    color = MaterialTheme.colorScheme.primary,
                    style = MaterialTheme.typography.labelLarge,
                )
                LinearProgressIndicator(
                    progress = { (stepIndex + 1f) / ProfileStep.entries.size },
                    modifier = Modifier.fillMaxWidth(),
                )
                ScreenHeading(stringResource(step.heading))
                Text(stringResource(step.guidance), color = MaterialTheme.colorScheme.onSurfaceVariant)
                when (step) {
                    ProfileStep.Ownership -> {
                        CheckRow(stringResource(R.string.onboarding_consent), ownsProfile) { ownsProfile = it }
                        if (consentAttempted && !ownsProfile) {
                            Text(stringResource(R.string.onboarding_consent_error), color = MaterialTheme.colorScheme.error)
                        }
                        CheckRow(stringResource(R.string.onboarding_data_consent), consent) { consent = it }
                        if (consentAttempted && !consent) {
                            Text(stringResource(R.string.onboarding_data_consent_error), color = MaterialTheme.colorScheme.error)
                        }
                    }
                    ProfileStep.Basics -> Fields(
                        answers, R.string.gallery_name, R.string.onboarding_community,
                        R.string.onboarding_tongue, R.string.onboarding_current_city, R.string.onboarding_native_city,
                    )
                    ProfileStep.Background -> Fields(
                        answers, R.string.onboarding_education, R.string.onboarding_career, R.string.onboarding_about,
                    )
                    ProfileStep.Family -> Fields(
                        answers, R.string.onboarding_family_details, R.string.onboarding_lifestyle,
                        R.string.onboarding_tradition,
                    )
                    ProfileStep.Photo -> {
                        if (photoSelected) {
                            Text(stringResource(R.string.onboarding_photo_selected))
                            SecondaryAction(stringResource(R.string.onboarding_remove_photo), { photoSelected = false })
                        }
                        SecondaryAction(stringResource(R.string.onboarding_pick_photo), {
                            pickPhoto.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                        })
                    }
                    ProfileStep.Preferences -> {
                        Fields(answers, R.string.onboarding_partner)
                        CheckRow(stringResource(R.string.onboarding_visibility), discoverable) { discoverable = it }
                    }
                    ProfileStep.Review -> {
                        val name = answers[R.string.gallery_name].orEmpty().trim()
                        val city = answers[R.string.onboarding_current_city].orEmpty().trim()
                        ProfileSummary(name.ifBlank { stringResource(R.string.gallery_sample_profile) }, city)
                        if (photoSelected) Text(stringResource(R.string.onboarding_photo_selected))
                        listOf(R.string.onboarding_education, R.string.onboarding_career, R.string.onboarding_about)
                            .forEach { label ->
                                val detail = answers[label].orEmpty().trim()
                                if (detail.isNotBlank()) {
                                    Text(stringResource(label), style = MaterialTheme.typography.titleMedium)
                                    Text(detail)
                                }
                            }
                        CheckRow(stringResource(R.string.onboarding_visibility), discoverable) { discoverable = it }
                    }
                }
                PrimaryAction(
                    stringResource(if (step == ProfileStep.Review) R.string.onboarding_submit else R.string.onboarding_next),
                    onClick = {
                        when {
                            step == ProfileStep.Ownership && (!ownsProfile || !consent) -> consentAttempted = true
                            step == ProfileStep.Review -> status = ReviewStatus.Pending
                            else -> stepIndex++
                        }
                    },
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }
    }
    if (showStatuses) ActionSheet(stringResource(R.string.onboarding_preview_status), { showStatuses = false }) {
        ReviewStatus.entries.forEach { option ->
            SecondaryAction(stringResource(option.title), {
                status = option
                showStatuses = false
            })
        }
    }
}

@Composable
private fun Fields(answers: MutableMap<Int, String>, vararg labels: Int) {
    labels.forEach { label ->
        FormField(
            stringResource(label),
            answers[label].orEmpty(),
            onValueChange = { answers[label] = it },
            singleLine = label != R.string.onboarding_about,
        )
    }
}

@Composable
private fun CheckRow(label: String, checked: Boolean, onCheckedChange: (Boolean) -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().heightIn(min = Dimensions.TouchTarget)
            .toggleable(checked, role = Role.Checkbox, onValueChange = onCheckedChange),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.Small),
    ) {
        Checkbox(checked, onCheckedChange = null)
        Text(label)
    }
}
