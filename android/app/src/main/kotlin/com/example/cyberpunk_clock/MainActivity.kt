package com.example.cyberpunk_clock

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var permissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cyberpunk_clock/ble_permissions")
            .setMethodCallHandler { call, result ->
                if (call.method == "requestScanPermissions") {
                    requestScanPermissions(result)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun requestScanPermissions(result: MethodChannel.Result) {
        if (!packageManager.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH_LE)) {
            result.error("BLE_UNSUPPORTED", "Bluetooth Low Energy is unavailable on this device.", null)
            return
        }

        val permissions = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            listOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
        } else {
            listOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }
        val missing = permissions.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        when {
            missing.isEmpty() -> result.success(true)
            permissionResult != null -> result.error("REQUEST_PENDING", "A permission request is already open.", null)
            else -> {
                permissionResult = result
                requestPermissions(missing.toTypedArray(), BLE_PERMISSION_REQUEST)
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == BLE_PERMISSION_REQUEST) {
            val result = permissionResult
            permissionResult = null
            result?.success(grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED })
        }
    }

    companion object {
        private const val BLE_PERMISSION_REQUEST = 710
    }
}
