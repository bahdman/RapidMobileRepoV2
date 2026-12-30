package ng.rapidapp.mobile

import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ng.rapidapp.mobile/config",
        ).setMethodCallHandler { call, result ->
            if (call.method == "hasMapsKey") result.success(hasMapsKey()) else result.notImplemented()
        }
    }

    private fun hasMapsKey(): Boolean {
        val info = packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA)
        return !info.metaData?.getString("com.google.android.geo.API_KEY").isNullOrBlank()
    }
}
