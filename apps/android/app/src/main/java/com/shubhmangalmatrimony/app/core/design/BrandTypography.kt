package com.shubhmangalmatrimony.app.core.design

import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import com.shubhmangalmatrimony.app.R

@OptIn(androidx.compose.ui.text.ExperimentalTextApi::class)
private fun variableFamily(id: Int, italic: Int? = null): FontFamily = FontFamily(
    buildList {
        for (weight in listOf(FontWeight.Normal, FontWeight.Medium, FontWeight.SemiBold, FontWeight.Bold)) {
            val variation = FontVariation.Settings(FontVariation.weight(weight.weight))
            add(Font(id, weight, variationSettings = variation))
            if (italic != null) add(Font(italic, weight, FontStyle.Italic, variationSettings = variation))
        }
    }
)

@Composable
internal fun brandTypography(): Typography {
    val language = LocalConfiguration.current.locales[0].language
    return remember(language) {
        val sans = variableFamily(
            when (language) {
                "mr" -> R.font.noto_devanagari
                "kn" -> R.font.noto_kannada
                else -> R.font.manrope
            },
        )
        val editorial = if (language == "en") {
            variableFamily(R.font.cormorant, R.font.cormorant_italic)
        } else sans
        val default = Typography()
        fun TextStyle.sans() = copy(fontFamily = sans, letterSpacing = 0.sp)
        fun editorial(size: Int, height: Int) = TextStyle(
            fontFamily = editorial, fontWeight = FontWeight.SemiBold,
            fontSize = size.sp, lineHeight = height.sp,
        )
        Typography(
            displayLarge = editorial(52, 52),
            displayMedium = editorial(44, 46),
            displaySmall = editorial(38, 42),
            headlineLarge = editorial(38, 42),
            headlineMedium = editorial(32, 36),
            headlineSmall = editorial(28, 32),
            titleLarge = editorial(26, 30),
            titleMedium = default.titleMedium.sans().copy(fontWeight = FontWeight.SemiBold),
            titleSmall = default.titleSmall.sans(),
            bodyLarge = default.bodyLarge.sans(),
            bodyMedium = default.bodyMedium.sans(),
            bodySmall = default.bodySmall.sans(),
            labelLarge = default.labelLarge.sans().copy(fontWeight = FontWeight.SemiBold),
            labelMedium = default.labelMedium.sans().copy(fontWeight = FontWeight.SemiBold),
            labelSmall = default.labelSmall.sans(),
        )
    }
}
