package io.github.aiashao.tinyferry

import android.content.ContentValues
import android.content.Context
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import org.json.JSONArray
import java.io.File
import java.io.FileOutputStream
import java.io.OutputStream
import java.net.HttpURLConnection
import java.net.URI
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean

data class PendingMacFile(
    val id: String,
    val name: String,
    val size: Long,
    val mimeType: String,
)

internal fun parseOutbox(json: String): List<PendingMacFile> {
    val array = JSONArray(json)
    return buildList(array.length()) {
        for (index in 0 until array.length()) {
            val item = array.getJSONObject(index)
            val id = runCatching { UUID.fromString(item.getString("id")).toString() }
                .getOrElse { throw IllegalArgumentException("Mac 返回了无效的文件标识", it) }
            val size = item.getLong("size")
            require(size >= 0) { "Mac 返回了无效的文件大小" }
            add(
                PendingMacFile(
                    id = id,
                    name = sanitizeFilename(item.getString("name")),
                    size = size,
                    mimeType = item.optString("mimeType", "application/octet-stream"),
                ),
            )
        }
    }
}

private fun sanitizeFilename(value: String): String {
    val basename = value.substringAfterLast('/').substringAfterLast('\\')
        .replace(Regex("[\\u0000-\\u001f]"), "_")
        .trim()
    return basename.takeIf { it.isNotEmpty() && it != "." && it != ".." } ?: "unnamed-file"
}

class MacReceiver(private val context: Context) {
    fun list(receiver: PairedReceiver): List<PendingMacFile> {
        val connection = open(receiver, "/v1/outbox", "GET")
        try {
            val code = connection.responseCode
            if (code !in 200..299) throw responseError(connection, code)
            return parseOutbox(connection.inputStream.bufferedReader().use { it.readText() })
        } finally {
            connection.disconnect()
        }
    }

    fun receiveAll(
        receiver: PairedReceiver,
        files: List<PendingMacFile>,
        cancelled: AtomicBoolean,
        onFile: (index: Int, total: Int, name: String) -> Unit,
        onProgress: (receivedBytes: Long, totalBytes: Long) -> Unit,
    ) {
        val totalBytes = files.sumOf { it.size }.coerceAtLeast(1)
        var completedBytes = 0L
        files.forEachIndexed { index, file ->
            if (cancelled.get()) throw TransferCancelledException()
            onFile(index + 1, files.size, file.name)
            download(receiver, file, cancelled) { fileBytes ->
                onProgress(completedBytes + fileBytes, totalBytes)
            }
            acknowledge(receiver, file.id)
            completedBytes += file.size
        }
    }

    private fun download(
        receiver: PairedReceiver,
        file: PendingMacFile,
        cancelled: AtomicBoolean,
        onProgress: (Long) -> Unit,
    ) {
        val connection = open(receiver, "/v1/outbox/${file.id}", "GET")
        try {
            val code = connection.responseCode
            if (code !in 200..299) throw responseError(connection, code)
            if (Build.VERSION.SDK_INT >= 29) {
                saveWithMediaStore(file, connection, cancelled, onProgress)
            } else {
                saveLegacy(file, connection, cancelled, onProgress)
            }
        } finally {
            connection.disconnect()
        }
    }

    private fun saveWithMediaStore(
        file: PendingMacFile,
        connection: HttpURLConnection,
        cancelled: AtomicBoolean,
        onProgress: (Long) -> Unit,
    ) {
        val resolver = context.contentResolver
        val destination = modernDestination(file)
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, file.name)
            put(MediaStore.MediaColumns.MIME_TYPE, file.mimeType)
            put(MediaStore.MediaColumns.RELATIVE_PATH, destination.relativePath)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = requireNotNull(resolver.insert(destination.collection, values)) { "无法创建手机文件" }
        try {
            val output = requireNotNull(resolver.openOutputStream(uri, "w")) { "无法写入手机文件" }
            output.use { copyDownload(connection, it, file, cancelled, onProgress) }
            resolver.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
        } catch (error: Throwable) {
            resolver.delete(uri, null, null)
            throw error
        }
    }

    @Suppress("DEPRECATION")
    private fun saveLegacy(
        file: PendingMacFile,
        connection: HttpURLConnection,
        cancelled: AtomicBoolean,
        onProgress: (Long) -> Unit,
    ) {
        val root = Environment.getExternalStoragePublicDirectory(
            when {
                file.mimeType.startsWith("image/") -> Environment.DIRECTORY_PICTURES
                file.mimeType.startsWith("video/") -> Environment.DIRECTORY_MOVIES
                file.mimeType.startsWith("audio/") -> Environment.DIRECTORY_MUSIC
                else -> Environment.DIRECTORY_DOWNLOADS
            },
        )
        val directory = File(root, "TinyFerry").apply { mkdirs() }
        val destination = allocateLegacyDestination(directory, file.name)
        try {
            FileOutputStream(destination).use { copyDownload(connection, it, file, cancelled, onProgress) }
            MediaScannerConnection.scanFile(context, arrayOf(destination.path), arrayOf(file.mimeType), null)
        } catch (error: Throwable) {
            destination.delete()
            throw error
        }
    }

    private fun copyDownload(
        connection: HttpURLConnection,
        output: OutputStream,
        file: PendingMacFile,
        cancelled: AtomicBoolean,
        onProgress: (Long) -> Unit,
    ) {
        var received = 0L
        connection.inputStream.use { input ->
            val buffer = ByteArray(64 * 1_024)
            while (true) {
                if (cancelled.get()) throw TransferCancelledException()
                val count = input.read(buffer)
                if (count < 0) break
                output.write(buffer, 0, count)
                received += count
                onProgress(received)
            }
        }
        check(received == file.size) { "文件接收不完整" }
    }

    private fun acknowledge(receiver: PairedReceiver, id: String) {
        val connection = open(receiver, "/v1/outbox/$id", "DELETE")
        try {
            val code = connection.responseCode
            if (code !in 200..299) throw responseError(connection, code)
        } finally {
            connection.disconnect()
        }
    }

    private fun open(receiver: PairedReceiver, path: String, method: String): HttpURLConnection =
        (URI("${receiver.baseUrl}$path").toURL().openConnection() as HttpURLConnection).apply {
            requestMethod = method
            connectTimeout = 10_000
            readTimeout = 5 * 60_000
            setRequestProperty("Authorization", "Bearer ${receiver.token}")
        }

    private fun responseError(connection: HttpURLConnection, code: Int): IllegalStateException {
        val detail = connection.errorStream?.bufferedReader()?.use { it.readText() }.orEmpty()
        return IllegalStateException("Mac 返回了 HTTP $code${if (detail.isBlank()) "" else "：$detail"}")
    }

    private fun modernDestination(file: PendingMacFile): ModernDestination = when {
        file.mimeType.startsWith("image/") -> ModernDestination(
            MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
            "${Environment.DIRECTORY_PICTURES}/TinyFerry",
        )
        file.mimeType.startsWith("video/") -> ModernDestination(
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
            "${Environment.DIRECTORY_MOVIES}/TinyFerry",
        )
        file.mimeType.startsWith("audio/") -> ModernDestination(
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
            "${Environment.DIRECTORY_MUSIC}/TinyFerry",
        )
        else -> ModernDestination(
            MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
            "${Environment.DIRECTORY_DOWNLOADS}/TinyFerry",
        )
    }

    private fun allocateLegacyDestination(directory: File, name: String): File {
        var candidate = File(directory, name)
        val stem = candidate.nameWithoutExtension
        val extension = candidate.extension.takeIf { it.isNotEmpty() }?.let { ".$it" }.orEmpty()
        var suffix = 1
        while (candidate.exists()) {
            candidate = File(directory, "$stem-$suffix$extension")
            suffix += 1
        }
        return candidate
    }

    private data class ModernDestination(val collection: Uri, val relativePath: String)
}
