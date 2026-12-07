package com.geostamp.watermark.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

val Ink = Color(0xFF0B0E13)
val Surface1 = Color(0xFF141922)
val Surface2 = Color(0xFF1D2430)
val Accent = Color(0xFFFFC400)
val AccentBlue = Color(0xFF4DA3FF)
val TextMain = Color(0xFFF2F5F9)
val TextDim = Color(0xFF9AA5B5)

private val scheme = darkColorScheme(
    primary = Accent,
    onPrimary = Color(0xFF201A00),
    secondary = AccentBlue,
    onSecondary = Color(0xFF00121F),
    background = Ink,
    onBackground = TextMain,
    surface = Surface1,
    onSurface = TextMain,
    surfaceVariant = Surface2,
    onSurfaceVariant = TextDim,
    outline = Color(0xFF333C4A),
)

@Composable
fun GeoStampTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = scheme, content = content)
}