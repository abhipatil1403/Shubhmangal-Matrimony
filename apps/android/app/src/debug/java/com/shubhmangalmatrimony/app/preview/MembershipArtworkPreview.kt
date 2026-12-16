package com.shubhmangalmatrimony.app.preview

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.core.design.ScreenBack
import com.shubhmangalmatrimony.app.core.design.ScreenColumn
import com.shubhmangalmatrimony.app.core.design.ScreenHeading

@Composable
internal fun MembershipArtworkPreview(onBack: () -> Unit) {
    ScreenColumn {
        ScreenBack(onBack)
        ScreenHeading(stringResource(R.string.preview_membership_artwork))
        val artwork = listOf(
            R.string.preview_premium_artwork to R.drawable.membership_premium,
            R.string.preview_signature_artwork to R.drawable.membership_signature,
            R.string.preview_assisted_artwork to R.drawable.assisted_matchmaking,
        )
        artwork.forEach { (title, image) ->
            Text(stringResource(title), Modifier.semantics { heading() }, style = MaterialTheme.typography.titleLarge)
            Image(
                painterResource(image),
                contentDescription = null,
                modifier = Modifier.fillMaxWidth().aspectRatio(3f / 2f).clip(MaterialTheme.shapes.medium),
            )
        }
    }
}
