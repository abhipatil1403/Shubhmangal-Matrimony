package com.shubhmangalmatrimony.app.core.design

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SecondaryScrollableTabRow
import androidx.compose.material3.SecondaryTabRow
import androidx.compose.material3.Surface
import androidx.compose.material3.Tab
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextAlign

@Composable
internal fun MemberScaffold(
    labels: List<String>,
    selectedIndex: Int,
    onSelected: (Int) -> Unit,
    content: @Composable (PaddingValues) -> Unit,
) {
    val expandedLabels = LocalDensity.current.fontScale > 1.3f
    val tabs: @Composable () -> Unit = {
        labels.forEachIndexed { index, label ->
            Tab(
                selected = index == selectedIndex,
                onClick = { onSelected(index) },
                modifier = Modifier.heightIn(min = Dimensions.TouchTarget),
            ) {
                Text(
                    label,
                    modifier = Modifier.padding(vertical = Spacing.Small),
                    style = MaterialTheme.typography.labelMedium,
                    textAlign = TextAlign.Center,
                )
            }
        }
    }
    Scaffold(
        content = content,
        bottomBar = {
            Surface(color = MaterialTheme.colorScheme.surface) {
                Column(Modifier.navigationBarsPadding()) {
                    HorizontalDivider()
                    if (expandedLabels) {
                        SecondaryScrollableTabRow(
                            selectedTabIndex = selectedIndex,
                            edgePadding = Spacing.XSmall,
                            divider = {},
                            containerColor = MaterialTheme.colorScheme.surface,
                            tabs = tabs,
                        )
                    } else {
                        SecondaryTabRow(
                            selectedTabIndex = selectedIndex,
                            divider = {},
                            containerColor = MaterialTheme.colorScheme.surface,
                            tabs = tabs,
                        )
                    }
                }
            }
        },
    )
}
