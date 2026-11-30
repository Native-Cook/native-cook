package com.ngocdevv.nativecook.blocks.media.particledispersion

internal class NativeProcessingException(
  val code: String,
  message: String,
  cause: Throwable? = null
) : RuntimeException(message, cause)
