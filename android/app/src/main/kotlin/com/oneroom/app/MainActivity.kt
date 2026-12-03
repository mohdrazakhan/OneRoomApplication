package com.oneroom.app

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.oneroom.app/screen_security"

    override fun onCreate(savedInstanceState: Bundle?) {
        repairCorruptedFirebaseAuthKeysetIfNeeded()
        super.onCreate(savedInstanceState)
    }

    /**
     * If Android Auto Backup restored Firebase Auth's encrypted SharedPreferences
     * without its hardware-bound AndroidKeyStore key, FirebearStorageCryptoHelper
     * fails to decrypt on every launch and drops the session. Clear only the
     * orphaned auth prefs file when its KeyStore key is missing so FirebaseAuth
     * can create a fresh, working keyset.
     */
    private fun repairCorruptedFirebaseAuthKeysetIfNeeded() {
        try {
            val sharedPrefsDir = File(applicationInfo.dataDir, "shared_prefs")
            if (!sharedPrefsDir.exists() || !sharedPrefsDir.isDirectory) return

            val authPrefsFiles = sharedPrefsDir.listFiles { _, name ->
                name.startsWith("com.google.firebase.auth.api.Store.") && name.endsWith(".xml")
            } ?: return
            if (authPrefsFiles.isEmpty()) return

            val keyStore = KeyStore.getInstance("AndroidKeyStore")
            keyStore.load(null)
            var hasValidFirebearKey = false
            for (alias in keyStore.aliases().toList()) {
                if (alias.startsWith("firebear_main_key_id_for_storage_crypto")) {
                    try {
                        if (keyStore.getKey(alias, null) != null) {
                            hasValidFirebearKey = true
                            break
                        }
                    } catch (_: Throwable) {
                        // Corrupted key entry
                    }
                }
            }
            if (!hasValidFirebearKey) {
                for (file in authPrefsFiles) {
                    file.delete()
                }
            }
        } catch (_: Throwable) {
            // Never block app launch
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "enableSecureMode" -> {
                    window.setFlags(
                        WindowManager.LayoutParams.FLAG_SECURE,
                        WindowManager.LayoutParams.FLAG_SECURE
                    )
                    result.success(true)
                }
                "disableSecureMode" -> {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
