package com.novium.novium_mobile

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.charset.StandardCharsets
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.novium.novium_mobile/files"
        private const val REQ_CREATE_JSON = 4101
        private const val REQ_OPEN_JSON = 4102
        private const val MAX_IMPORT_BYTES = 16 * 1024 * 1024
    }

    private val ioExecutor = Executors.newSingleThreadExecutor()
    private var pendingResult: MethodChannel.Result? = null
    private var pendingSaveContent: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveJsonFile" -> {
                        if (pendingResult != null) {
                            result.error("BUSY", "Another file dialog is already open.", null)
                            return@setMethodCallHandler
                        }
                        val fileName = call.argument<String>("fileName") ?: "novium-snapshot.json"
                        val content = call.argument<String>("content") ?: ""
                        pendingResult = result
                        pendingSaveContent = content
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "application/json"
                            putExtra(Intent.EXTRA_TITLE, fileName)
                        }
                        try {
                            startActivityForResult(intent, REQ_CREATE_JSON)
                        } catch (e: Exception) {
                            pendingResult = null
                            pendingSaveContent = null
                            result.error("UNAVAILABLE", e.message, null)
                        }
                    }

                    "pickJsonFile" -> {
                        if (pendingResult != null) {
                            result.error("BUSY", "Another file dialog is already open.", null)
                            return@setMethodCallHandler
                        }
                        pendingResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(
                                Intent.EXTRA_MIME_TYPES,
                                arrayOf("application/json", "text/plain", "application/octet-stream"),
                            )
                        }
                        try {
                            startActivityForResult(intent, REQ_OPEN_JSON)
                        } catch (e: Exception) {
                            pendingResult = null
                            result.error("UNAVAILABLE", e.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_CREATE_JSON) {
            val result = pendingResult
            val content = pendingSaveContent
            pendingResult = null
            pendingSaveContent = null
            if (result == null) return
            val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (uri == null || content == null) {
                result.success(false)
                return
            }
            ioExecutor.execute {
                try {
                    contentResolver.openOutputStream(uri, "wt")?.use { out ->
                        out.write(content.toByteArray(StandardCharsets.UTF_8))
                        out.flush()
                    } ?: throw IllegalStateException("Could not open selected file.")
                    runOnUiThread { result.success(true) }
                } catch (e: Exception) {
                    runOnUiThread { result.error("WRITE_FAILED", e.message, null) }
                }
            }
            return
        }

        if (requestCode == REQ_OPEN_JSON) {
            val result = pendingResult
            pendingResult = null
            if (result == null) return
            val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (uri == null) {
                result.success(null)
                return
            }
            ioExecutor.execute {
                try {
                    val bytes = contentResolver.openInputStream(uri)?.use { input ->
                        val out = ByteArrayOutputStream()
                        val buf = ByteArray(16 * 1024)
                        var total = 0
                        while (true) {
                            val read = input.read(buf)
                            if (read <= 0) break
                            total += read
                            if (total > MAX_IMPORT_BYTES) {
                                throw IllegalStateException("Selected snapshot exceeds the 16 MB limit.")
                            }
                            out.write(buf, 0, read)
                        }
                        out.toByteArray()
                    } ?: throw IllegalStateException("Could not read selected file.")
                    val text = String(bytes, StandardCharsets.UTF_8)
                    runOnUiThread { result.success(text) }
                } catch (e: Exception) {
                    runOnUiThread { result.error("READ_FAILED", e.message, null) }
                }
            }
            return
        }

        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        ioExecutor.shutdown()
        super.onDestroy()
    }
}
