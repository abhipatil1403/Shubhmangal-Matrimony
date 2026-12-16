package com.shubhmangalmatrimony.app.preview

import android.util.Patterns
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.navigation.NavGraphBuilder
import androidx.navigation.NavHostController
import androidx.navigation.compose.composable
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.*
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
        ScreenBack(onBack)
        ScreenHeading(stringResource(page.heading))
        Text(stringResource(page.guidance), color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (emailNeeded) {
            FormField(
                stringResource(R.string.preview_email), email, { email = it },
                errorText = if (submitted && invalidEmail) stringResource(R.string.preview_email_error) else null,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = if (passwordNeeded) ImeAction.Next else ImeAction.Done),
                focusRequester = emailFocus,
            )
        }
        if (passwordNeeded) {
            FormField(
                stringResource(R.string.preview_password), password, { password = it; signInComplete = false },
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
                    TextButton(onClick = { visible = !visible }, modifier = Modifier.heightIn(min = Dimensions.TouchTarget)) {
                        Text(stringResource(if (visible) R.string.preview_hide else R.string.preview_show))
                    }
                },
                focusRequester = passwordFocus,
            )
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
                SecondaryAction(stringResource(R.string.preview_forgot), { onNavigate(AuthPage.Forgot) })
                SecondaryAction(stringResource(R.string.preview_create), { onNavigate(AuthPage.Create) })
            }
            AuthPage.Confirm, AuthPage.RecoverySent ->
                SecondaryAction(stringResource(R.string.preview_sign_in), { onNavigate(AuthPage.SignIn) })
            AuthPage.Restricted, AuthPage.Maintenance, AuthPage.Update ->
                SecondaryAction(stringResource(R.string.preview_hub), { onExit() })
            else -> Unit
        }
    }
}
