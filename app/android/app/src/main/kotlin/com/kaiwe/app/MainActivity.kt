package com.kaiwe.app

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.UUID

class MainActivity : FlutterActivity() {
    companion object {
        private const val DELIVERY_ID_EXTRA = "com.kaiwe.app.file_open.delivery_id"
        private const val DELIVERY_PATH_EXTRA = "com.kaiwe.app.file_open.delivery_path"
        private const val DELIVERY_ACKNOWLEDGED_EXTRA =
            "com.kaiwe.app.file_open.delivery_acknowledged"
    }

    private data class FileOpenDelivery(val id: String, val path: String) {
        fun toArguments(): Map<String, String> = mapOf("id" to id, "path" to path)
    }

    private var pendingFile: FileOpenDelivery? = null
    private var methodChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.kaiwe.app/file_open")
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getPendingFile" -> result.success(pendingFile?.toArguments())
                "acknowledgeFileOpen" -> {
                    val deliveryId = call.arguments as? String
                    val acknowledged = deliveryId != null && pendingFile?.id == deliveryId
                    if (acknowledged) {
                        pendingFile = null
                        intent
                            ?.takeIf { it.getStringExtra(DELIVERY_ID_EXTRA) == deliveryId }
                            ?.putExtra(DELIVERY_ACKNOWLEDGED_EXTRA, true)
                    }
                    result.success(acknowledged)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        if (intent == null) return
        val action = intent.action
        val data = intent.data
        if (Intent.ACTION_VIEW == action && data != null) {
            if (intent.getBooleanExtra(DELIVERY_ACKNOWLEDGED_EXTRA, false)) return

            val deliveryId = intent.getStringExtra(DELIVERY_ID_EXTRA)
                ?: UUID.randomUUID().toString().also {
                    intent.putExtra(DELIVERY_ID_EXTRA, it)
                }
            val resolvedPath = intent.getStringExtra(DELIVERY_PATH_EXTRA)
                ?.takeIf { File(it).exists() }
                ?: resolveUri(data)?.also {
                    intent.putExtra(DELIVERY_PATH_EXTRA, it)
                }
            if (resolvedPath != null) {
                val delivery = FileOpenDelivery(deliveryId, resolvedPath)
                pendingFile = delivery
                methodChannel?.invokeMethod("onFileOpened", delivery.toArguments())
            }
        }
    }

    private fun resolveUri(uri: Uri): String? {
        if (uri.scheme == "file") {
            return uri.path
        } else if (uri.scheme == "content") {
            try {
                val tempFile = File.createTempFile("incoming-", ".learn", cacheDir)
                contentResolver.openInputStream(uri)?.use { inputStream ->
                    FileOutputStream(tempFile).use { outputStream ->
                        inputStream.copyTo(outputStream)
                    }
                } ?: return null
                return tempFile.absolutePath
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
        return null
    }
}
