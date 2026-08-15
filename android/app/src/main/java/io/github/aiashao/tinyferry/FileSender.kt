package io.github.aiashao.tinyferry

import android.content.ContentResolver
import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URI
import java.util.concurrent.atomic.AtomicBoolean

data class UploadItem(
    val uri: Uri,
    val displayName: String,
    val mimeType: String,
    val size: Long,
    val temporaryFile: File? = null,
)

class FileSender(private val context: Context) {
    fun prepare(uri: Uri): UploadItem {
        val resolver = context.contentResolver
        var displayName = "shared-file"
        var size = -1L
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                val sizeIndex = cursor.getColumnIndex(OpenableColumns.SIZE)
                if (nameIndex >= 0) displayName = cursor.getString(nameIndex) ?: displayName
                if (sizeIndex >= 0 && !cursor.isNull(sizeIndex)) size = cursor.getLong(sizeIndex)
            }
        }

        val mimeType = resolver.getType(uri) ?: "application/octet-stream"
        if (size >= 0) return UploadItem(uri, displayName, mimeType, size)

        val temporary = File.createTempFile("tinyferry-", ".upload", context.cacheDir)
        resolver.openInputStream(uri).use { input ->
            requireNotNull(input) { "Could not open $displayName" }
            FileOutputStream(temporary).use { output -> input.copyTo(output) }
        }
        return UploadItem(uri, displayName, mimeType, temporary.length(), temporary)
    }

    fun checkReceiver(receiver: PairedReceiver) {
        val connection = URI("${receiver.baseUrl}/v1/status").toURL().openConnection() as HttpURLConnection
        try {
            connection.requestMethod = "GET"
            connection.connectTimeout = 5_000
            connection.readTimeout = 5_000
            connection.setRequestProperty("Authorization", "Bearer ${receiver.token}")
            val code = connection.responseCode
            if (code != HttpURLConnection.HTTP_OK) {
                throw IllegalStateException("Mac returned HTTP $code")
            }
        } finally {
            connection.disconnect()
        }
    }

    fun upload(
        receiver: PairedReceiver,
        item: UploadItem,
        cancelled: AtomicBoolean,
        onProgress: (Long) -> Unit,
    ) {
        val connection = URI("${receiver.baseUrl}/v1/files").toURL().openConnection() as HttpURLConnection
        try {
            connection.requestMethod = "POST"
            connection.doOutput = true
            connection.connectTimeout = 10_000
            connection.readTimeout = 5 * 60_000
            connection.setFixedLengthStreamingMode(item.size)
            connection.setRequestProperty("Authorization", "Bearer ${receiver.token}")
            connection.setRequestProperty("Content-Type", "application/octet-stream")
            connection.setRequestProperty("X-TinyFerry-Name", Uri.encode(item.displayName))
            connection.setRequestProperty("X-TinyFerry-Mime", Uri.encode(item.mimeType))

            openInput(item, context.contentResolver).use { input ->
                connection.outputStream.use { output ->
                    val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                    var sent = 0L
                    while (true) {
                        if (cancelled.get()) throw TransferCancelledException()
                        val count = input.read(buffer)
                        if (count < 0) break
                        output.write(buffer, 0, count)
                        sent += count
                        onProgress(sent)
                    }
                }
            }

            val code = connection.responseCode
            if (code !in 200..299) {
                val detail = connection.errorStream?.bufferedReader()?.use { it.readText() }.orEmpty()
                throw IllegalStateException("Mac returned HTTP $code${if (detail.isBlank()) "" else ": $detail"}")
            }
        } finally {
            connection.disconnect()
            item.temporaryFile?.delete()
        }
    }

    private fun openInput(item: UploadItem, resolver: ContentResolver) =
        item.temporaryFile?.inputStream()
            ?: requireNotNull(resolver.openInputStream(item.uri)) { "Could not reopen ${item.displayName}" }
}

class TransferCancelledException : Exception("Transfer cancelled")

