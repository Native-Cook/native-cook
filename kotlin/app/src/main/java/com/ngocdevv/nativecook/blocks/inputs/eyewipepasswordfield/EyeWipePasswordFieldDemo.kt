package com.ngocdevv.nativecook.blocks.inputs.eyewipepasswordfield

import androidx.compose.runtime.Composable
import androidx.compose.ui.tooling.preview.Preview

/** The block fills the screen and keeps the status bar, so it is shown without a stage. */
@Composable
fun EyeWipePasswordFieldDemo() {
    EyeWipePasswordField(autoPlay = true)
}

@Preview
@Composable
private fun EyeWipePasswordFieldDemoPreview() {
    EyeWipePasswordFieldDemo()
}
