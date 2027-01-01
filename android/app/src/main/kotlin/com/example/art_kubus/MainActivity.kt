package com.art.kubus

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.os.PersistableBundle
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.google.ar.core.ArCoreApk
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel.Result

// local_auth (biometrics) requires a FragmentActivity.
class MainActivity: FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // No screenshots while a setup key or recovery codes are on screen.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "art.kubus/secure_screen")
            .setMethodCallHandler { call, result ->
                if (call.method != "setSecure") {
                    result.notImplemented()
                } else {
                    if (call.arguments == true) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "art.kubus/clipboard")
            .setMethodCallHandler { call, result ->
                val text = call.arguments as? String
                if (call.method != "copySensitive" || text == null) {
                    result.notImplemented()
                } else {
                    val clip = ClipData.newPlainText("art.kubus", text)
                    // Keeps the value out of the clipboard preview (Android 13).
                    clip.description.extras = PersistableBundle().apply {
                        putBoolean("android.content.extra.IS_SENSITIVE", true)
                    }
                    (getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager)
                        .setPrimaryClip(clip)
                    result.success(null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "art.kubus/system_ui")
            .setMethodCallHandler { call, result ->
                if (call.method == "androidSdkLevel") {
                    result.success(Build.VERSION.SDK_INT)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun handleMethodCall(call: MethodCall, result: Result) {
    when (call.method) {
        "checkARCoreSupport" -> {
            val availability = ArCoreApk.getInstance().checkAvailability(this)
            val isSupported = availability.isSupported || availability.isTransient
            result.success(isSupported)
        }
        else -> result.notImplemented()
    }
}
}
