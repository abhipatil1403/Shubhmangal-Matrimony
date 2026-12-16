package com.shubhmangalmatrimony.app.core.design

import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import com.shubhmangalmatrimony.app.R

internal enum class BrandIcon(val resource: Int) {
    Discover(R.drawable.icon_discover), Search(R.drawable.icon_search),
    Heart(R.drawable.icon_heart), Chat(R.drawable.icon_chat), Profile(R.drawable.icon_profile),
    Shield(R.drawable.icon_shield), People(R.drawable.icon_people), Appearance(R.drawable.icon_appearance),
    Gallery(R.drawable.icon_gallery), Grid(R.drawable.icon_grid), Forward(R.drawable.icon_forward),
    Back(R.drawable.icon_back), Language(R.drawable.icon_language), Eye(R.drawable.icon_eye),
    Hide(R.drawable.icon_hide), Filter(R.drawable.icon_filter), Bookmark(R.drawable.icon_bookmark),
    Photo(R.drawable.icon_photo), Add(R.drawable.icon_add), Mail(R.drawable.icon_mail),
    Pin(R.drawable.icon_pin), Work(R.drawable.icon_work), Check(R.drawable.icon_check),
    Send(R.drawable.icon_send), More(R.drawable.icon_more), Bell(R.drawable.icon_bell),
    Help(R.drawable.icon_help), Lock(R.drawable.icon_lock),
}

@Composable
internal fun BrandGlyph(
    icon: BrandIcon,
    modifier: Modifier = Modifier,
    description: String? = null,
    tint: Color = LocalContentColor.current,
) {
    Icon(painterResource(icon.resource), description, modifier, tint)
}
