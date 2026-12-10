package com.elmeasure.decor_lens

import com.google.ar.core.ArCoreApk
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // The 3D AR camera view.
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "decor_lens/ar_view",
            ArDecorViewFactory(messenger, lifecycle),
        )

        // Lets the app ask whether this phone can do 3D AR before opening it.
        MethodChannel(messenger, "decor_lens/arcore").setMethodCallHandler { call, result ->
            when (call.method) {
                "availability" ->
                    try {
                        result.success(ArCoreApk.getInstance().checkAvailability(this).name)
                    } catch (e: Exception) {
                        result.success("UNKNOWN_ERROR")
                    }
                "requestInstall" ->
                    try {
                        ArCoreApk.getInstance().requestInstall(this, true)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("INSTALL_FAILED", e.message, null)
                    }
                else -> result.notImplemented()
            }
        }
    }
}
