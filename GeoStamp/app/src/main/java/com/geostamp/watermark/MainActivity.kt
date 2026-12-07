package com.geostamp.watermark

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.SystemBarStyle
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Surface
import androidx.compose.ui.Modifier
import com.geostamp.watermark.ui.EditorRoute
import com.geostamp.watermark.ui.GeoStampTheme
import com.geostamp.watermark.ui.Ink

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // 应用是深色界面，强制使用浅色系统栏图标，避免系统处于浅色模式时图标看不清
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
        )
        setContent {
            GeoStampTheme {
                Surface(modifier = Modifier.fillMaxSize(), color = Ink) {
                    EditorRoute()
                }
            }
        }
    }
}
