package health.studyu.app

import com.it_nomads.fluttersecurestorage.FlutterSecureStorage
import com.it_nomads.fluttersecurestorage.FlutterSecureStorageConfig
import com.it_nomads.fluttersecurestorage.SecurePreferencesCallback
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

    private fun readSecureStorageKeys(result: MethodChannel.Result) {
        // The plugin caches its settings. Use a separate instance and leave
        // migration and reset to the regular storage path.
        val storage = FlutterSecureStorage(applicationContext)
        val config = FlutterSecureStorageConfig(
            mapOf("resetOnError" to "false", "migrateOnAlgorithmChange" to "false")
        )
        try {
            storage.initialize(config, object : SecurePreferencesCallback<Void> {
                override fun onSuccess(unused: Void?) {
                    try {
                        result.success(storage.readAll().keys.toList())
                    } catch (_: Exception) {
                        result.error("read_failed", null, null)
                    }
                }

                override fun onError(error: Exception) {
                    result.error("read_failed", null, null)
                }
            })
        } catch (_: Exception) {
            result.error("read_failed", null, null)
        }
    }
}
