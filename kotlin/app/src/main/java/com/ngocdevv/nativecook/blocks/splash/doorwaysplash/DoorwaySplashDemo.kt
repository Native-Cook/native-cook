package com.ngocdevv.nativecook.blocks.splash.doorwaysplash

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview

@Composable
fun DoorwaySplashDemo() {
    DoorwaySplash(modifier = Modifier.fillMaxSize(), autoPlay = true)
}

@Preview
@Composable
private fun DoorwaySplashDemoPreview() {
    DoorwaySplashDemo()
}
