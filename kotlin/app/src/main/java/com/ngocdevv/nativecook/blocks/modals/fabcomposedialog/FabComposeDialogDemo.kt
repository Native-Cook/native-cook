package com.ngocdevv.nativecook.blocks.modals.fabcomposedialog

import androidx.compose.runtime.Composable
import androidx.compose.ui.tooling.preview.Preview

@Composable
fun FabComposeDialogDemo() {
    FabComposeDialog(autoPlay = true)
}

@Preview
@Composable
private fun FabComposeDialogDemoPreview() {
    FabComposeDialogDemo()
}
