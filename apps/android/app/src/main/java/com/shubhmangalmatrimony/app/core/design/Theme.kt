package com.shubhmangalmatrimony.app.core.design

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.colorResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.shape.RoundedCornerShape
import com.shubhmangalmatrimony.app.R

internal object Spacing {
    val XSmall = 8.dp
    val Small = 12.dp
    val Medium = 24.dp
    val Large = 40.dp
}

internal object Dimensions {
    val TouchTarget = 48.dp
    val ContentWidth = 520.dp
}

private val EditorialShapes = Shapes(
    small = RoundedCornerShape(8.dp),
    medium = RoundedCornerShape(12.dp),
    large = RoundedCornerShape(20.dp),
)

private val EditorialTypography = Typography(
    displaySmall = TextStyle(fontFamily = FontFamily.Serif, fontSize = 36.sp, lineHeight = 44.sp),
    headlineLarge = TextStyle(
        fontFamily = FontFamily.Serif,
        fontSize = 32.sp,
        lineHeight = 40.sp,
    ),
    headlineMedium = TextStyle(fontFamily = FontFamily.Serif, fontSize = 28.sp, lineHeight = 36.sp),
    titleLarge = TextStyle(fontFamily = FontFamily.Serif, fontSize = 22.sp, lineHeight = 28.sp),
)

@Composable
internal fun ShubhmangalTheme(darkTheme: Boolean, content: @Composable () -> Unit) {
    val burgundy = colorResource(R.color.brand_burgundy)
    val champagne = colorResource(R.color.brand_champagne)
    val ivory = colorResource(R.color.brand_ivory)
    val charcoal = colorResource(R.color.brand_charcoal)
    val stone = colorResource(R.color.brand_stone)
    val white = colorResource(R.color.brand_white)

    val scheme = if (darkTheme) {
        darkColorScheme(
            primary = champagne,
            onPrimary = charcoal,
            primaryContainer = burgundy,
            onPrimaryContainer = white,
            secondary = champagne,
            onSecondary = charcoal,
            secondaryContainer = Color(0xFF4C382A),
            onSecondaryContainer = ivory,
            tertiary = ivory,
            onTertiary = charcoal,
            tertiaryContainer = Color(0xFF4C382A),
            onTertiaryContainer = ivory,
            background = charcoal,
            onBackground = ivory,
            surface = charcoal,
            onSurface = ivory,
            surfaceVariant = Color(0xFF403B38),
            onSurfaceVariant = Color(0xFFD4C9C3),
            surfaceTint = champagne,
            outline = Color(0xFFA69A94),
            outlineVariant = Color(0xFF655953),
            surfaceContainerHigh = Color(0xFF37302D),
            surfaceContainerLow = Color(0xFF2E2A28),
            surfaceContainer = Color(0xFF332D2A),
            error = Color(0xFFFFB4AB),
            onError = Color(0xFF690005),
            inverseSurface = ivory,
            inverseOnSurface = charcoal,
            inversePrimary = burgundy,
        )
    } else {
        lightColorScheme(
            primary = burgundy,
            onPrimary = white,
            primaryContainer = Color(0xFFF8DFE4),
            onPrimaryContainer = Color(0xFF681127),
            secondary = Color(0xFF735438),
            onSecondary = white,
            secondaryContainer = champagne,
            onSecondaryContainer = charcoal,
            tertiary = Color(0xFF59473C),
            onTertiary = white,
            tertiaryContainer = Color(0xFFF3E3D3),
            onTertiaryContainer = charcoal,
            background = ivory,
            onBackground = charcoal,
            surface = ivory,
            onSurface = charcoal,
            surfaceVariant = Color(0xFFEFE4DC),
            onSurfaceVariant = Color(0xFF655E59),
            surfaceTint = burgundy,
            outline = stone,
            outlineVariant = Color(0xFFCDC1BA),
            surfaceContainerHigh = Color(0xFFF2E7DE),
            surfaceContainerLow = Color(0xFFF6EFE7),
            surfaceContainer = Color(0xFFF4EBE2),
            error = Color(0xFF9B2521),
            onError = white,
            inverseSurface = charcoal,
            inverseOnSurface = ivory,
            inversePrimary = champagne,
        )
    }

    MaterialTheme(colorScheme = scheme, typography = EditorialTypography, shapes = EditorialShapes, content = content)
}
