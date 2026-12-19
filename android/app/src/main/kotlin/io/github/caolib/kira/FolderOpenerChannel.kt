package io.github.caolib.kira

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Environment
import android.provider.DocumentsContract
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * 打开 Android 外部存储目录的轻量通道。
 *
 * 所有系统调用与 Intent 拉起均做完整防御；无论遇到何种 ROM 差异或异常都只返回
 * false 交由 Dart 层降级，绝不向外抛出导致应用崩溃。
 */
internal class FolderOpenerChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) {
    private val channel = MethodChannel(messenger, CHANNEL_NAME)

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "openFolder" -> {
                        val path = call.argument<String>("path")?.trim()
                        if (path.isNullOrEmpty()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        result.success(openFolderSafely(path))
                    }
                    else -> result.notImplemented()
                }
            } catch (t: Throwable) {
                Log.w(TAG, "Folder opener channel call failed: ${call.method}", t)
                try {
                    result.success(false)
                } catch (_: Throwable) {
                    // 忽略二次回复异常，确保绝不崩溃。
                }
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
    }

    private fun openFolderSafely(rawPath: String): Boolean {
        if (activity.isFinishing || activity.isDestroyed) return false

        val documentId = resolveExternalDocumentId(rawPath) ?: return false
        val documentUri = try {
            DocumentsContract.buildDocumentUri(EXTERNAL_STORAGE_AUTHORITY, documentId)
        } catch (t: Throwable) {
            Log.w(TAG, "Failed to build document URI for $documentId", t)
            return false
        }

        val candidates = listOf(
            buildViewIntent(documentUri, DocumentsContract.Document.MIME_TYPE_DIR),
            buildViewIntent(documentUri, "resource/folder"),
            buildViewIntent(documentUri, null),
        )

        for (intent in candidates) {
            try {
                activity.startActivity(intent)
                return true
            } catch (t: Throwable) {
                Log.d(TAG, "Folder intent attempt failed (${intent.type}): ${t.javaClass.simpleName}")
            }
        }
        return false
    }

    private fun buildViewIntent(uri: Uri, mimeType: String?): Intent {
        return Intent(Intent.ACTION_VIEW).apply {
            if (mimeType != null) {
                setDataAndType(uri, mimeType)
            } else {
                data = uri
            }
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
    }

    private fun resolveExternalDocumentId(rawPath: String): String? {
        val file = File(rawPath)
        val normalized = normalizePath(
            try {
                file.canonicalPath
            } catch (_: Throwable) {
                file.absolutePath
            },
        )
        if (!normalized.startsWith("/")) return null

        val primaryRoots = buildPrimaryRoots()
        for (root in primaryRoots) {
            if (normalized == root) {
                return "primary:"
            }
            if (normalized.startsWith("$root/")) {
                val relative = normalized.substring(root.length + 1).trimStart('/')
                return "primary:$relative"
            }
        }

        // 外置 SD 卡 / USB 卷：/storage/<VOLUME_ID>[/<relative>]
        val match = SECONDARY_STORAGE_REGEX.matchEntire(normalized)
        if (match != null) {
            val volumeId = match.groupValues[1]
            if (volumeId.isNotEmpty() && volumeId != "emulated" && volumeId != "self") {
                val relative = match.groupValues[2].trimStart('/')
                return "$volumeId:$relative"
            }
        }
        return null
    }

    private fun buildPrimaryRoots(): List<String> {
        val roots = linkedSetOf<String>()
        try {
            @Suppress("DEPRECATION")
            val external = Environment.getExternalStorageDirectory()
            if (external != null) {
                roots.add(normalizePath(external.absolutePath))
                try {
                    roots.add(normalizePath(external.canonicalPath))
                } catch (_: Throwable) {
                }
            }
        } catch (_: Throwable) {
        }
        roots.add("/storage/emulated/0")
        roots.add("/sdcard")
        return roots.filter { it.isNotEmpty() }.sortedByDescending { it.length }
    }

    private fun normalizePath(path: String): String {
        var result = path.trim().replace('\\', '/')
        while (result.length > 1 && result.endsWith('/')) {
            result = result.dropLast(1)
        }
        return result
    }

    companion object {
        private const val TAG = "KiraFolderOpener"
        private const val CHANNEL_NAME = "io.github.caolib.kira/folder_opener"
        private const val EXTERNAL_STORAGE_AUTHORITY = "com.android.externalstorage.documents"
        private val SECONDARY_STORAGE_REGEX = Regex("^/storage/([^/]+)(?:/(.*))?$")
    }
}
