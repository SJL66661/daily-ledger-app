package com.example.daily_ledger

import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channel = "daily_ledger/auto_record"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isPermissionGranted" ->
                        result.success(AutoRecordService.isPermissionGranted(this))
                    "openPermissionSettings" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("OPEN_SETTINGS", e.message, null)
                        }
                    }
                    "setEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        AutoRecordService.setEnabled(this, enabled)
                        result.success(true)
                    }
                    "isEnabled" -> result.success(AutoRecordService.isEnabled(this))
                    "drainEvents" -> result.success(AutoRecordService.drain(this))
                    else -> result.notImplemented()
                }
            }
    }
}
