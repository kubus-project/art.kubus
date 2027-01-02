package com.art.kubus.ar.android

import android.app.Activity
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.platform.PlatformViewRegistry

class KubusArAndroidPlugin : FlutterPlugin, ActivityAware {
    private var registry: PlatformViewRegistry? = null
    private var activity: Activity? = null
    private var messenger: BinaryMessenger? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        registry = binding.platformViewRegistry
        messenger = binding.binaryMessenger
        registerFactory()
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        registry = null
        messenger = null
        activity = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        registerFactory()
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
        registerFactory()
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    private fun registerFactory() {
        val currentRegistry = registry ?: return
        val currentMessenger = messenger ?: return
        currentRegistry.registerViewFactory(
            VIEW_TYPE,
            KubusArPlatformViewFactory({ activity }, currentMessenger),
        )
    }

    companion object {
        const val VIEW_TYPE = "kubus_ar_android"
    }
}
