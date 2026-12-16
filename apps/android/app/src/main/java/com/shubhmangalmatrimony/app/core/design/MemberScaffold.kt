package com.shubhmangalmatrimony.app.core.design

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp

@Composable
internal fun MemberScaffold(
    labels: List<String>,
    icons: List<BrandIcon>,
    selectedIndex: Int,
    onSelected: (Int) -> Unit,
    content: @Composable (PaddingValues) -> Unit,
) {
    val expandedLabels = LocalDensity.current.fontScale > 1.3f
    Scaffold(
        content = content,
        bottomBar = {
            Surface(color = MaterialTheme.colorScheme.surface) {
                Column(Modifier.navigationBarsPadding()) {
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    val rowModifier = if (expandedLabels) Modifier.horizontalScroll(rememberScrollState()) else Modifier
                    Row(rowModifier.fillMaxWidth().selectableGroup(), verticalAlignment = Alignment.CenterVertically) {
                        labels.forEachIndexed { index, label ->
                            val selected = index == selectedIndex
                            val tint = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant
                            val width = if (expandedLabels) Modifier.widthIn(min = 92.dp) else Modifier.weight(1f)
                            Column(
                                width.heightIn(min = 66.dp).selectable(selected, role = Role.Tab) { onSelected(index) }
                                    .padding(horizontal = 3.dp, vertical = 7.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
                            ) {
                                Surface(
                                    color = if (selected) MaterialTheme.colorScheme.primaryContainer else MaterialTheme.colorScheme.surface,
                                    shape = MaterialTheme.shapes.small,
                                ) {
                                    BrandGlyph(icons[index], Modifier.padding(horizontal = 11.dp, vertical = 3.dp).size(21.dp), tint = tint)
                                }
                                Text(label, color = tint, textAlign = TextAlign.Center, style = MaterialTheme.typography.labelSmall)
                            }
                        }
                    }
                }
            }
        },
    )
}
