package health.studyu.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(
            messenger,
            "health.studyu.app/secure_storage_diagnostics",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "readKeys" -> readSecureStorageKeys(result)
                else -> result.notImplemented()
            }
        }
    }

    // Reads only the key names from the file of flutter_secure_storage's
    // default AndroidOptions. The plugin's initialize() can write cipher
    // markers and keysets, and readAll() fails on one unreadable value.
    private fun readSecureStorageKeys(result: MethodChannel.Result) {
        val prefix = "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIHNlY3VyZSBzdG9yYWdlCg_"
        try {
            val keys = getSharedPreferences("FlutterSecureStorage", MODE_PRIVATE).all.keys
                .filter { it.startsWith(prefix) }
                .map { it.removePrefix(prefix) }
            result.success(keys)
        } catch (_: Exception) {
            result.error("read_failed", null, null)
        }
    }
}
