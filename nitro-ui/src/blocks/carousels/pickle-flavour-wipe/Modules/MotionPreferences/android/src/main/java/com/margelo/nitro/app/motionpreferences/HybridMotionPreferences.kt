package com.margelo.nitro.app.motionpreferences

import android.animation.ValueAnimator

class HybridMotionPreferences : HybridMotionPreferencesSpec() {
  override fun isReducedMotionEnabled(): Boolean = !ValueAnimator.areAnimatorsEnabled()

  companion object : HybridMotionPreferencesSpec.Companion {
    override fun constructor() = HybridMotionPreferences()
  }
}
