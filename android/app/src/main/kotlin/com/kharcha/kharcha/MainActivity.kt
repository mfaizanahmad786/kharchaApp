package com.kharcha.kharcha

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.Settings
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.util.concurrent.Executors

/**
 * local_auth needs a FragmentActivity to host the system biometric prompt,
 * so this extends FlutterFragmentActivity rather than FlutterActivity.
 *
 * It also lets the app save and open one file at a time through the system
 * picker, for backups, and set its bill reminders.
 */
class MainActivity : FlutterFragmentActivity() {
    private var pending: MethodChannel.Result? = null
    private var toSave: ByteArray? = null

    /** The chosen file may live in the cloud, so it is never touched on the main thread. */
    private val io = Executors.newSingleThreadExecutor()

    private val saver =
        registerForActivityResult(ActivityResultContracts.StartActivityForResult()) {
            save(it.data?.data)
        }

    private val opener =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { open(it) }

    private var asking: MethodChannel.Result? = null

    private val asker =
        registerForActivityResult(ActivityResultContracts.RequestPermission()) {
            asking?.success(it)
            asking = null
        }

    private fun notificationsAllowed() =
        NotificationManagerCompat.from(this).areNotificationsEnabled()

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    /** The bill whose reminder was tapped, the first time it is asked. */
    private fun takeOpened(): String? {
        val again = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        val opened = intent.getStringExtra(Reminders.OPENED)
        intent.removeExtra(Reminders.OPENED)
        return if (again) null else opened
    }

    private fun configureReminders(flutterEngine: FlutterEngine) =
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kharcha/reminders")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "allowed" -> result.success(notificationsAllowed())
                    "request" ->
                        if (notificationsAllowed() ||
                            asking != null ||
                            Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU
                        ) {
                            result.success(notificationsAllowed())
                        } else {
                            asking = result
                            asker.launch(Manifest.permission.POST_NOTIFICATIONS)
                        }
                    "openSettings" -> {
                        startActivity(
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            } else {
                                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                                    .setData(Uri.fromParts("package", packageName, null))
                            },
                        )
                        result.success(null)
                    }
                    "set" -> {
                        Reminders.set(applicationContext, call.arguments<List<Map<String, Any>>>() ?: emptyList())
                        result.success(null)
                    }
                    "takeOpened" -> result.success(takeOpened())
                    else -> result.notImplemented()
                }
            }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        configureReminders(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kharcha/files")
            .setMethodCallHandler { call, result ->
                if (pending != null) {
                    result.error("busy", "Another file is being chosen", null)
                    return@setMethodCallHandler
                }
                pending = result
                try {
                    when (call.method) {
                        "save" -> {
                            toSave = call.argument<ByteArray>("bytes")
                            saver.launch(
                                Intent(Intent.ACTION_CREATE_DOCUMENT)
                                    .addCategory(Intent.CATEGORY_OPENABLE)
                                    .setType(call.argument<String>("mimeType"))
                                    .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")),
                            )
                        }
                        "open" -> opener.launch(arrayOf("*/*"))
                        else -> {
                            pending = null
                            result.notImplemented()
                        }
                    }
                } catch (e: ActivityNotFoundException) {
                    finish { it.error("no_picker", "This phone has no file picker", null) }
                }
            }
    }

    private fun save(uri: Uri?) {
        val bytes = toSave
        toSave = null
        if (uri == null) return finish { it.success(false) }
        io.execute {
            try {
                // Null when Android restarted the app behind the picker.
                if (bytes == null) throw IOException("Nothing to save")
                (contentResolver.openOutputStream(uri, "wt") ?: throw IOException("No stream"))
                    .use { it.write(bytes) }
                finish { it.success(true) }
            } catch (e: Exception) {
                // An empty file would look like a backup until the day it is needed.
                runCatching { DocumentsContract.deleteDocument(contentResolver, uri) }
                finish { it.error("save_failed", e.message, null) }
            }
        }
    }

    private fun open(uri: Uri?) {
        if (uri == null) return finish { it.success(null) }
        io.execute {
            try {
                val out = ByteArrayOutputStream()
                (contentResolver.openInputStream(uri) ?: throw IOException("No stream")).use {
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val n = it.read(buffer)
                        if (n < 0) break
                        out.write(buffer, 0, n)
                        if (out.size() > MAX_BYTES) throw IOException("Too big")
                    }
                }
                finish { it.success(out.toByteArray()) }
            } catch (e: Exception) {
                finish { it.error("open_failed", e.message, null) }
            }
        }
    }

    private fun finish(answer: (MethodChannel.Result) -> Unit) = runOnUiThread {
        val result = pending
        pending = null
        result?.let(answer)
    }

    override fun onDestroy() {
        io.shutdown()
        super.onDestroy()
    }

    private companion object {
        /** Far beyond any ledger, and well short of a video picked by mistake. */
        const val MAX_BYTES = 32 * 1024 * 1024
    }
}
