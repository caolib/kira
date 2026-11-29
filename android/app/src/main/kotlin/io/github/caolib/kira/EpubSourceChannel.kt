package io.github.caolib.kira

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Process
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.security.MessageDigest
import java.util.UUID

/** Native document grants, not file_picker's temporary paths. */
internal class EpubSourceChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val resolver get() = activity.contentResolver
    private val channel = MethodChannel(messenger, "io.github.caolib.kira/epub_source")
    private var pending: MethodChannel.Result? = null
    private val incoming = ArrayDeque<Uri>()
    private val selection = mutableMapOf<String, SelectedDocument>()

    companion object {
        private const val REQUEST = 0x4550
        private const val READ = Intent.FLAG_GRANT_READ_URI_PERMISSION
        private const val WRITE = Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        private const val MAX_BYTES = 128L * 1024 * 1024
        private const val TAG = "KiraEpubSource"
        private const val MAX_INCOMING = 8

        fun isIncoming(intent: Intent?): Boolean =
            intent?.action == Intent.ACTION_VIEW && intent.data?.scheme == "content" &&
                intent.type.equals("application/epub+zip", ignoreCase = true)
    }

    private data class SelectedDocument(val uri: Uri, val flags: Int)

    fun enqueue(intent: Intent?) {
        if (!isIncoming(intent)) return
        val uri = intent?.data ?: return
        if (incoming.size >= MAX_INCOMING) return
        incoming.addLast(uri)
        channel.invokeMethod("incomingAvailable", null)
    }

    private fun stageIncoming(call: MethodCall, result: MethodChannel.Result) {
        val uri = incoming.removeFirstOrNull()
        if (uri == null) {
            result.success(null)
            return
        }
        runIo(call.method, result) {
            // Do not use this application's broader provider permissions for
            // an externally supplied URI without a document grant.
            requireTransientRead(uri)
            val name = documentName(uri) ?: "EPUB.epub"
            stage(uri, call)
            name
        }
    }

    private fun runIo(method: String, result: MethodChannel.Result, action: () -> Any?) {
        Thread({
            try {
                val value = action()
                activity.runOnUiThread { result.success(value) }
            } catch (error: Exception) {
                val code = when (error) {
                    is SourceError -> error.code
                    is FileNotFoundException, is SecurityException -> "source_unavailable"
                    else -> "source_io"
                }
                Log.w(TAG, "$method: $code (${error.javaClass.simpleName})")
                activity.runOnUiThread { result.error(code, null, null) }
            }
        }, "epub-source").start()
    }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "pick" -> pick(result)
                "discardSelection" -> {
                    (call.arguments as? List<*>)?.filterIsInstance<String>()?.forEach(selection::remove)
                    result.success(null)
                }
                "stageSelection", "linkSelection" -> accessSelection(call, result)
                "incomingCount" -> result.success(incoming.size)
                "stageIncoming" -> stageIncoming(call, result)
                "stage", "verify", "delete", "release" -> runIo(call.method, result) {
                    access(call)
                    null
                }
                else -> result.notImplemented()
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        pending?.success(emptyList<Any>())
        pending = null
        selection.clear()
        incoming.clear()
    }

    @Suppress("DEPRECATION")
    private fun pick(result: MethodChannel.Result) {
        if (pending != null || selection.isNotEmpty()) {
            result.error("source_busy", null, null)
            return
        }
        pending = result
        try {
            activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/epub+zip", "application/octet-stream", "application/zip"))
                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                addFlags(READ or WRITE or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            }, REQUEST)
        } catch (error: Exception) {
            pending = null
            Log.w(TAG, "Picker unavailable", error)
            result.error("source_unavailable", null, null)
        }
    }

    fun onActivityResult(request: Int, code: Int, data: Intent?): Boolean {
        if (request != REQUEST) return false
        val result = pending ?: return true
        if (code != Activity.RESULT_OK || data == null) {
            pending = null
            result.success(emptyList<Any>())
            return true
        }
        val uris = linkedSetOf<Uri>()
        data.data?.let(uris::add)
        data.clipData?.let { clip ->
            for (i in 0 until clip.itemCount) clip.getItemAt(i).uri?.let(uris::add)
        }
        val flags = data.flags and (READ or WRITE)
        Thread({
            val files = uris.mapNotNull { uri ->
                if (uri.scheme != "content") return@mapNotNull null
                val name = try {
                    documentName(uri)
                } catch (error: Exception) {
                    Log.w(TAG, "Cannot read selected document name (${error.javaClass.simpleName})")
                    null
                } ?: "EPUB.epub"
                name to SelectedDocument(uri, flags)
            }
            activity.runOnUiThread {
                if (pending !== result) return@runOnUiThread
                pending = null
                result.success(files.map { (name, document) ->
                    val ticket = UUID.randomUUID().toString()
                    selection[ticket] = document
                    mapOf("name" to name, "ticket" to ticket)
                })
            }
        }, "epub-pick").start()
        return true
    }

    private fun requireTransientRead(uri: Uri) {
        if (activity.checkUriPermission(uri, Process.myPid(), Process.myUid(), READ) !=
            PackageManager.PERMISSION_GRANTED) {
            throw SourceError("source_unavailable")
        }
    }

    private fun accessSelection(call: MethodCall, result: MethodChannel.Result) {
        val linking = call.method == "linkSelection"
        val ticket = if (linking) call.arguments as? String else call.argument<String>("ticket")
        val document = selection.remove(ticket)
        if (document == null) {
            result.error("source_unavailable", null, null)
            return
        }
        runIo(call.method, result) {
            val (uri, flags) = document
            requireTransientRead(uri)
            if (linking) {
                requireDocument(uri)
                if (flags and READ == 0) throw SourceError("source_unavailable")
                try {
                    resolver.takePersistableUriPermission(uri, flags)
                } catch (error: SecurityException) {
                    if (flags and WRITE == 0) throw error
                    Log.w(TAG, "Persistable write access denied; retrying read access", error)
                    resolver.takePersistableUriPermission(uri, READ)
                }
                requireReadGrant(uri)
                uri.toString()
            } else {
                stage(uri, call)
                null
            }
        }
    }

    private fun requireDocument(uri: Uri) {
        if (uri.scheme != "content" || !DocumentsContract.isDocumentUri(activity, uri)) {
            throw SourceError("source_unavailable")
        }
    }

    private fun requireReadGrant(uri: Uri) {
        if (resolver.persistedUriPermissions.none { it.uri == uri && it.isReadPermission }) {
            throw SourceError("source_unavailable")
        }
    }

    private fun access(call: MethodCall) {
        val uri = Uri.parse(call.argument<String>("token") ?: throw SourceError("source_unavailable"))
        if (call.method == "release") {
            for (permission in resolver.persistedUriPermissions.filter { it.uri == uri }) {
                val flags = (if (permission.isReadPermission) READ else 0) or
                    (if (permission.isWritePermission) WRITE else 0)
                if (flags != 0) resolver.releasePersistableUriPermission(uri, flags)
            }
            return
        }
        requireDocument(uri)
        requireReadGrant(uri)
        if (call.method == "stage") {
            stage(uri, call)
            return
        }
        val deleting = call.method == "delete"
        if (deleting && resolver.persistedUriPermissions.none { it.uri == uri && it.isWritePermission }) {
            throw SourceError("source_delete_denied")
        }
        val size = call.argument<Number>("size")?.toLong() ?: 0
        val digest = call.argument<String>("digest")
        if (size !in 1L..MAX_BYTES || digest == null) throw SourceError("source_changed")
        val hash = MessageDigest.getInstance("SHA-256")
        val length = stream(uri, size, "source_changed") { bytes, count -> hash.update(bytes, 0, count) }
        val actual = hash.digest().joinToString("") { "%02x".format(it) }
        if (length != size || actual != digest) throw SourceError("source_changed")
        if (deleting) {
            try {
                if (!DocumentsContract.deleteDocument(resolver, uri)) throw SourceError("source_delete_denied")
            } catch (error: UnsupportedOperationException) {
                Log.w(TAG, "Document provider does not support deletion", error)
                throw SourceError("source_delete_denied")
            }
        }
    }

    private fun documentName(uri: Uri): String? =
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }

    private fun stage(uri: Uri, call: MethodCall) {
        val path = call.argument<String>("path") ?: throw IOException("Missing stage path")
        val target = File(path).canonicalFile
        val limit = (call.argument<Number>("limit")?.toLong() ?: 0).coerceAtMost(MAX_BYTES)
        val root = File(activity.applicationInfo.dataDir, "app_flutter/epub_library_v1").canonicalFile
        val directory = target.parentFile ?: throw IOException("Invalid stage path")
        if (limit <= 0 || target.name != "source.epub" ||
            directory.parentFile != root || !directory.name.startsWith(".import-") ||
            !target.createNewFile()) {
            throw IOException("Invalid stage path")
        }
        target.outputStream().buffered().use { output ->
            stream(uri, limit, "source_too_large") { bytes, count -> output.write(bytes, 0, count) }
        }
    }

    private fun stream(uri: Uri, limit: Long, exceeded: String, consume: (ByteArray, Int) -> Unit): Long {
        val input = resolver.openInputStream(uri) ?: throw SourceError("source_unavailable")
        var total = 0L
        input.use {
            val buffer = ByteArray(256 * 1024)
            while (true) {
                val count = it.read(buffer)
                if (count < 0) break
                total += count
                if (total > limit) throw SourceError(exceeded)
                consume(buffer, count)
            }
        }
        return total
    }

    private class SourceError(val code: String) : IOException(code)
}
