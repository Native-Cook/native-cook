package com.ngocdevv.nativecook

import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import com.ngocdevv.nativecook.gallery.GalleryApp

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Edge to edge with transparent bars; the gallery picks their icon colour for the screen on show.
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.auto(Color.TRANSPARENT, Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.auto(Color.TRANSPARENT, Color.TRANSPARENT),
        )
        super.onCreate(savedInstanceState)
        // `--es block <slug>` on the launch intent opens that block at once, without a tap.
        val initialSlug = intent.getStringExtra("block")
        // `--ez recording true` (or `--es recording 1`) hides the block menu's handle for a recording.
        val recording = intent.getBooleanExtra("recording", false) || intent.getStringExtra("recording") == "1"
        setContent {
            GalleryApp(initialSlug = initialSlug, showHandle = !recording)
        }
    }
}
