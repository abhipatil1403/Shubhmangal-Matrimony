package com.shubhmangalmatrimony.app.preview

import androidx.activity.compose.BackHandler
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
    Preferences(R.string.onboarding_preferences, R.string.onboarding_preferences_body),
    Review(R.string.onboarding_review, R.string.onboarding_review_body),
}

@Composable
internal fun OnboardingPreview(onExit: () -> Unit) {
    var stepIndex by remember { mutableIntStateOf(0) }
    var submitted by remember { mutableStateOf(false) }
    var consent by remember { mutableStateOf(false) }
    var consentAttempted by remember { mutableStateOf(false) }
    var discoverable by remember { mutableStateOf(false) }
    val answers = remember { mutableStateMapOf<Int, String>() }
    val step = ProfileStep.entries[stepIndex]

    fun back() {
        when {
            submitted -> submitted = false
            stepIndex > 0 -> stepIndex--
            else -> onExit()
        }
    }
    BackHandler(enabled = submitted || stepIndex > 0) { back() }

    key(stepIndex, submitted) {
        ScreenColumn {
            ScreenBack(::back)
            if (submitted) {
                StatusPanel(
                    stringResource(R.string.onboarding_pending),
                    stringResource(R.string.onboarding_pending_body),
                    actionLabel = stringResource(R.string.done),
                    onAction = onExit,
                )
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
                        CheckRow(stringResource(R.string.onboarding_consent), consent) { consent = it }
                        if (consentAttempted && !consent) {
                            Text(stringResource(R.string.onboarding_consent_error), color = MaterialTheme.colorScheme.error)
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
                    ProfileStep.Preferences -> {
                        Fields(answers, R.string.onboarding_partner)
                        CheckRow(stringResource(R.string.onboarding_visibility), discoverable) { discoverable = it }
                    }
                    ProfileStep.Review -> {
                        val name = answers[R.string.gallery_name].orEmpty().trim()
                        val city = answers[R.string.onboarding_current_city].orEmpty().trim()
                        ProfileSummary(name.ifBlank { stringResource(R.string.gallery_sample_profile) }, city)
                        CheckRow(stringResource(R.string.onboarding_visibility), discoverable) { discoverable = it }
                    }
                }
                PrimaryAction(
                    stringResource(if (step == ProfileStep.Review) R.string.onboarding_submit else R.string.onboarding_next),
                    onClick = {
                        when {
                            step == ProfileStep.Ownership && !consent -> consentAttempted = true
                            step == ProfileStep.Review -> submitted = true
                            else -> stepIndex++
                        }
                    },
                    modifier = Modifier.fillMaxWidth(),
                )
            }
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
