package com.shubhmangalmatrimony.app.preview

import android.util.Patterns
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.autofill.ContentType
import androidx.compose.ui.semantics.contentType
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.navigation.NavGraphBuilder
import androidx.navigation.NavHostController
import androidx.navigation.compose.composable
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*
import com.shubhmangalmatrimony.app.feature.welcome.BrandWordmark
import kotlinx.coroutines.delay

internal enum class AuthPage(
    @param:StringRes val heading: Int,
    @param:StringRes val guidance: Int,
) {
    SignIn(R.string.preview_sign_in, R.string.preview_sign_in_body),
    Create(R.string.preview_create, R.string.preview_create_body),
    Confirm(R.string.preview_confirm, R.string.preview_confirm_body),
    Forgot(R.string.preview_forgot, R.string.preview_forgot_body),
    RecoverySent(R.string.preview_recovery_sent, R.string.preview_recovery_body),
    Reset(R.string.preview_reset, R.string.preview_reset_body),
    Restricted(R.string.preview_restricted, R.string.preview_restricted_body),
    Maintenance(R.string.preview_maintenance, R.string.preview_maintenance_body),
    Update(R.string.preview_update, R.string.preview_update_body),
    Pending(R.string.auth_pending, R.string.auth_pending_body),
    ExpiredLink(R.string.auth_expired_link, R.string.auth_expired_link_body),
    SessionExpired(R.string.auth_session_expired, R.string.auth_session_expired_body),
    Policy(R.string.auth_policy, R.string.auth_policy_body),
}

internal fun NavGraphBuilder.authPreviewRoutes(nav: NavHostController) {
    AuthPage.entries.forEach { page ->
        composable(page.name) {
            AuthPreview(
                page = page,
                onBack = { nav.popBackStack() },
                onNavigate = { nav.navigate(it.name) { launchSingleTop = true } },
                onExit = { nav.popBackStack(PreviewHome, inclusive = false) },
            )
        }
    }
}

@Composable
private fun AuthPreview(
    page: AuthPage,
    onBack: () -> Unit,
    onNavigate: (AuthPage) -> Unit,
    onExit: () -> Unit,
) {
    val emailNeeded = page in listOf(AuthPage.SignIn, AuthPage.Create, AuthPage.Forgot)
    val passwordNeeded = page in listOf(AuthPage.SignIn, AuthPage.Create, AuthPage.Reset)
    val newPassword = page == AuthPage.Create || page == AuthPage.Reset
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var confirmation by remember { mutableStateOf("") }
    var submitted by remember { mutableStateOf(false) }
    var visible by remember { mutableStateOf(false) }
    var loading by remember { mutableStateOf(false) }
    var signInComplete by remember { mutableStateOf(false) }
    var acceptedPolicy by remember { mutableStateOf(false) }
    val keyboard = LocalSoftwareKeyboardController.current
    val emailFocus = remember { FocusRequester() }
    val passwordFocus = remember { FocusRequester() }
    val confirmationFocus = remember { FocusRequester() }
    val invalidEmail = emailNeeded && !Patterns.EMAIL_ADDRESS.matcher(email.trim()).matches()
    val invalidPassword = passwordNeeded && (if (newPassword) password.codePointCount(0, password.length) < 12 else password.isEmpty())
    val invalidConfirmation = page == AuthPage.Reset && confirmation != password
    LaunchedEffect(loading) {
        if (loading) {
            delay(450)
            loading = false
            when (page) {
                AuthPage.Create -> onNavigate(AuthPage.Confirm)
                AuthPage.Forgot -> onNavigate(AuthPage.RecoverySent)
                AuthPage.Reset -> onNavigate(AuthPage.SignIn)
                AuthPage.SignIn -> signInComplete = true
                else -> Unit
            }
        }
    }

    ScreenColumn {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            ScreenBack(onBack)
            Spacer(Modifier.weight(1f))
            BrandWordmark(Modifier.width(118.dp))
        }
        val statusIcon = when (page) {
            AuthPage.Confirm, AuthPage.RecoverySent, AuthPage.Pending -> BrandIcon.Mail
            AuthPage.Restricted, AuthPage.SessionExpired, AuthPage.ExpiredLink -> BrandIcon.Lock
            AuthPage.Maintenance, AuthPage.Update -> BrandIcon.Appearance
            AuthPage.Policy -> BrandIcon.Shield
            else -> null
        }
        if (statusIcon != null) IconTile(statusIcon)
        ScreenHeading(stringResource(page.heading))
        Text(stringResource(page.guidance), color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (emailNeeded) {
            FormField(
                stringResource(R.string.preview_email), email, { email = it },
                modifier = Modifier.semantics { contentType = ContentType.EmailAddress },
                errorText = if (submitted && invalidEmail) stringResource(R.string.preview_email_error) else null,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = if (passwordNeeded) ImeAction.Next else ImeAction.Done),
                focusRequester = emailFocus,
                leadingIcon = BrandIcon.Mail,
            )
        }
        if (passwordNeeded) {
            FormField(
                stringResource(R.string.preview_password), password, { password = it; signInComplete = false },
                modifier = Modifier.semantics { contentType = if (newPassword) ContentType.NewPassword else ContentType.Password },
                supportingText = if (newPassword) stringResource(R.string.preview_password_rule) else null,
                errorText = if (submitted && invalidPassword) stringResource(
                    if (newPassword) R.string.preview_password_rule else R.string.preview_password_error,
                ) else null,
                keyboardOptions = KeyboardOptions(
                    keyboardType = KeyboardType.Password,
                    imeAction = if (page == AuthPage.Reset) ImeAction.Next else ImeAction.Done,
                ),
                visualTransformation = if (visible) VisualTransformation.None else PasswordVisualTransformation(),
                trailingIcon = {
                    GlyphButton(
                        if (visible) BrandIcon.Hide else BrandIcon.Eye,
                        stringResource(if (visible) R.string.preview_hide else R.string.preview_show),
                        { visible = !visible },
                    )
                },
                focusRequester = passwordFocus,
            )
        }
        if (page == AuthPage.SignIn) {
            TextButton({ onNavigate(AuthPage.Forgot) }, Modifier.align(Alignment.End)) {
                Text(stringResource(R.string.preview_forgot))
            }
        }
        if (page == AuthPage.Create) {
            CheckRow(stringResource(R.string.auth_policy_accept), acceptedPolicy) { acceptedPolicy = it }
            if (submitted && !acceptedPolicy) {
                Text(stringResource(R.string.auth_policy_required), color = MaterialTheme.colorScheme.error)
            }
            TextButton({ onNavigate(AuthPage.Policy) }) { Text(stringResource(R.string.auth_policy)) }
        }
        if (page == AuthPage.Reset) {
            FormField(
                stringResource(R.string.preview_repeat_password), confirmation, { confirmation = it },
                errorText = if (submitted && invalidConfirmation) stringResource(R.string.preview_mismatch) else null,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                visualTransformation = if (visible) VisualTransformation.None else PasswordVisualTransformation(),
                focusRequester = confirmationFocus,
            )
        }
        if (emailNeeded || passwordNeeded) {
            val action = when (page) {
                AuthPage.Forgot -> R.string.preview_send_recovery
                AuthPage.Reset -> R.string.preview_save_password
                else -> page.heading
            }
            PrimaryAction(
                stringResource(action),
                onClick = {
                    submitted = true
                    when {
                        invalidEmail -> emailFocus.requestFocus()
                        invalidPassword -> passwordFocus.requestFocus()
                        invalidConfirmation -> confirmationFocus.requestFocus()
                        page == AuthPage.Create && !acceptedPolicy -> Unit
                        else -> {
                            keyboard?.hide()
                            loading = true
                        }
                    }
                },
                modifier = Modifier.fillMaxWidth(),
                loading = loading,
            )
        }
        when (page) {
            AuthPage.SignIn -> {
                if (signInComplete) Text(stringResource(R.string.preview_validation_complete))
                TextButton({ onNavigate(AuthPage.Create) }) { Text(stringResource(R.string.preview_create)) }
            }
            AuthPage.Confirm, AuthPage.RecoverySent, AuthPage.Pending, AuthPage.SessionExpired ->
                PrimaryAction(stringResource(R.string.preview_sign_in), { onNavigate(AuthPage.SignIn) }, Modifier.fillMaxWidth())
            AuthPage.ExpiredLink ->
                PrimaryAction(stringResource(R.string.preview_send_recovery), { onNavigate(AuthPage.Forgot) }, Modifier.fillMaxWidth())
            AuthPage.Restricted, AuthPage.Maintenance, AuthPage.Update ->
                SecondaryAction(stringResource(R.string.preview_hub), { onExit() })
            AuthPage.Policy -> TextButton(onBack) { Text(stringResource(R.string.done)) }
            else -> Unit
        }
    }
}
