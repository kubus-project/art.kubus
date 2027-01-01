package com.art.kubus.ar.android

import android.app.Activity
import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

internal class KubusArPlatformViewFactory(
    private val activityProvider: () -> Activity?,
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, id: Int, args: Any?): PlatformView {
        val activity = activityProvider() ?: (context as? Activity)
            ?: throw IllegalStateException("The Android AR view requires an attached activity.")
        return KubusArPlatformView(activity, context, messenger, id, args)
    }
}
