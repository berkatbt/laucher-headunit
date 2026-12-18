package id.omahama.retrohu_no_map

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var localMp3PlayerBridge: LocalMp3PlayerBridge? = null
    private var obdBluetoothBridge: ObdBluetoothBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        localMp3PlayerBridge =
            LocalMp3PlayerBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        obdBluetoothBridge =
            ObdBluetoothBridge(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        localMp3PlayerBridge?.handleActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        obdBluetoothBridge?.onRequestPermissionsResult(requestCode, grantResults)
        localMp3PlayerBridge?.onRequestPermissionsResult(requestCode, grantResults)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        localMp3PlayerBridge?.dispose()
        localMp3PlayerBridge = null
        obdBluetoothBridge?.dispose()
        obdBluetoothBridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
