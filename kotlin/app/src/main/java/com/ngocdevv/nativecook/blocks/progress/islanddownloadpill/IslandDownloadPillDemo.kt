package com.ngocdevv.nativecook.blocks.progress.islanddownloadpill

import androidx.compose.runtime.Composable
import androidx.compose.ui.tooling.preview.Preview

/** The block fills the screen and draws its own island, so it is shown without a stage. */
@Composable
fun IslandDownloadPillDemo() {
    IslandDownloadPill(autoPlay = true)
}

@Preview
@Composable
private fun IslandDownloadPillDemoPreview() {
    IslandDownloadPillDemo()
}
