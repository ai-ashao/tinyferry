package io.github.aiashao.tinyferry

import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import com.google.zxing.client.android.Intents
import com.journeyapps.barcodescanner.ScanContract
import com.journeyapps.barcodescanner.ScanOptions
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.roundToInt

class MainActivity : ComponentActivity() {
    private lateinit var pairingStore: PairingStore
    private lateinit var statusText: TextView
    private lateinit var receiverText: TextView
    private lateinit var progressBar: ProgressBar
    private lateinit var primaryButton: Button
    private lateinit var secondaryButton: Button

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val cancelled = AtomicBoolean(false)
    private var pendingUris: List<Uri> = emptyList()
    private var isShareFlow = false
    private var isBusy = false

    private val scanner = registerForActivityResult(ScanContract()) { result ->
        val value = result.contents ?: return@registerForActivityResult
        pairWithPayload(value)
    }

    private val picker = registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNotEmpty()) {
            pendingUris = uris
            isShareFlow = false
            startTransferIfReady()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pairingStore = PairingStore(this)
        buildContentView()
        readSharedUris(intent)
        renderIdleState()
        if (pendingUris.isNotEmpty()) startTransferIfReady()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        readSharedUris(intent)
        renderIdleState()
        startTransferIfReady()
    }

    override fun onDestroy() {
        cancelled.set(true)
        executor.shutdownNow()
        super.onDestroy()
    }

    private fun buildContentView() {
        val density = resources.displayMetrics.density
        val padding = (24 * density).roundToInt()
        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(padding, padding, padding, padding)
        }

        val title = TextView(this).apply {
            text = "TinyFerry"
            textSize = 30f
            setTextColor(Color.rgb(15, 23, 42))
            gravity = Gravity.CENTER
        }
        val subtitle = TextView(this).apply {
            text = "Send files directly to your Mac"
            textSize = 15f
            setTextColor(Color.rgb(100, 116, 139))
            gravity = Gravity.CENTER
            setPadding(0, (6 * density).roundToInt(), 0, (28 * density).roundToInt())
        }
        receiverText = TextView(this).apply {
            textSize = 18f
            setTextColor(Color.rgb(30, 41, 59))
            gravity = Gravity.CENTER
        }
        statusText = TextView(this).apply {
            textSize = 14f
            setTextColor(Color.rgb(71, 85, 105))
            gravity = Gravity.CENTER
            setPadding(0, (12 * density).roundToInt(), 0, (16 * density).roundToInt())
        }
        progressBar = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            max = 1_000
            visibility = View.GONE
        }
        primaryButton = Button(this).apply {
            isAllCaps = false
            setOnClickListener { handlePrimaryAction() }
        }
        secondaryButton = Button(this).apply {
            isAllCaps = false
            setOnClickListener { handleSecondaryAction() }
        }

        val fullWidth = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        fullWidth.setMargins(0, (10 * density).roundToInt(), 0, 0)
        container.addView(title, fullWidth)
        container.addView(subtitle, fullWidth)
        container.addView(receiverText, fullWidth)
        container.addView(statusText, fullWidth)
        container.addView(progressBar, fullWidth)
        container.addView(primaryButton, fullWidth)
        container.addView(secondaryButton, fullWidth)

        val scroll = ScrollView(this).apply { addView(container) }
        setContentView(scroll)
    }

    private fun renderIdleState() {
        val receiver = pairingStore.load()
        cancelled.set(false)
        isBusy = false
        progressBar.visibility = View.GONE
        receiverText.text = receiver?.let { "Paired with ${it.name}" } ?: "No Mac paired"

        if (pendingUris.isNotEmpty()) {
            statusText.text = if (receiver == null) {
                "Scan the QR code shown by TinyFerry on your Mac before sending."
            } else {
                "${pendingUris.size} ${if (pendingUris.size == 1) "file" else "files"} ready to send"
            }
            primaryButton.text = if (receiver == null) "Scan Mac QR code" else "Send now"
            secondaryButton.text = "Cancel"
        } else {
            statusText.text = if (receiver == null) {
                "Open TinyFerry on your Mac, then scan its pairing code."
            } else {
                "Share a screenshot, photo, video, or file and choose TinyFerry."
            }
            primaryButton.text = if (receiver == null) "Scan Mac QR code" else "Choose files"
            secondaryButton.text = if (receiver == null) "" else "Pair another Mac"
            secondaryButton.visibility = if (receiver == null) View.GONE else View.VISIBLE
        }
        primaryButton.isEnabled = true
        secondaryButton.isEnabled = true
    }

    private fun handlePrimaryAction() {
        val receiver = pairingStore.load()
        when {
            receiver == null -> launchScanner()
            pendingUris.isNotEmpty() -> startTransfer(receiver)
            else -> picker.launch(arrayOf("*/*"))
        }
    }

    private fun handleSecondaryAction() {
        if (isBusy) {
            cancelled.set(true)
            statusText.text = "Cancelling…"
            secondaryButton.isEnabled = false
            return
        }
        if (pendingUris.isNotEmpty()) {
            cancelled.set(true)
            if (isShareFlow) finish() else {
                pendingUris = emptyList()
                renderIdleState()
            }
        } else {
            launchScanner()
        }
    }

    private fun launchScanner() {
        val options = ScanOptions()
            .setDesiredBarcodeFormats(ScanOptions.QR_CODE)
            .setPrompt("Scan the TinyFerry code on your Mac")
            .setBeepEnabled(false)
            .setOrientationLocked(false)
        options.addExtra(Intents.Scan.SCAN_TYPE, Intents.Scan.MIXED_SCAN)
        scanner.launch(options)
    }

    private fun pairWithPayload(value: String) {
        val receiver = runCatching { PairedReceiver.parse(value) }.getOrElse {
            Toast.makeText(this, "This is not a valid TinyFerry pairing code.", Toast.LENGTH_LONG).show()
            return
        }

        cancelled.set(false)
        showBusy("Checking ${receiver.name}…")
        executor.execute {
            runCatching { FileSender(this).checkReceiver(receiver) }
                .onSuccess {
                    if (cancelled.get()) {
                        mainHandler.post { renderIdleState() }
                        return@onSuccess
                    }
                    pairingStore.save(receiver)
                    mainHandler.post {
                        Toast.makeText(this, "Paired with ${receiver.name}", Toast.LENGTH_SHORT).show()
                        renderIdleState()
                        if (pendingUris.isNotEmpty()) startTransfer(receiver)
                    }
                }
                .onFailure { error ->
                    mainHandler.post {
                        renderIdleState()
                        statusText.text = "Could not reach ${receiver.name}: ${error.userMessage()}"
                    }
                }
        }
    }

    private fun startTransferIfReady() {
        val receiver = pairingStore.load()
        if (receiver == null) {
            renderIdleState()
            launchScanner()
        } else {
            startTransfer(receiver)
        }
    }

    private fun startTransfer(receiver: PairedReceiver) {
        if (pendingUris.isEmpty()) return
        cancelled.set(false)
        showBusy("Preparing files…")
        val uris = pendingUris
        executor.execute {
            val sender = FileSender(this)
            var preparedItems: List<UploadItem> = emptyList()
            runCatching {
                val items = uris.map { sender.prepare(it) }
                preparedItems = items
                val totalBytes = items.sumOf { it.size }.coerceAtLeast(1L)
                var completedBytes = 0L

                items.forEachIndexed { index, item ->
                    val base = completedBytes
                    mainHandler.post { statusText.text = "Sending ${index + 1} of ${items.size}: ${item.displayName}" }
                    sender.upload(receiver, item, cancelled) { fileBytes ->
                        val progress = (((base + fileBytes).toDouble() / totalBytes) * 1_000).roundToInt().coerceIn(0, 1_000)
                        mainHandler.post { progressBar.progress = progress }
                    }
                    completedBytes += item.size
                }
            }.onSuccess {
                mainHandler.post {
                    progressBar.progress = 1_000
                    statusText.text = "Sent ${uris.size} ${if (uris.size == 1) "file" else "files"} to ${receiver.name}"
                    pendingUris = emptyList()
                    if (isShareFlow) {
                        Toast.makeText(this, "Sent to ${receiver.name}", Toast.LENGTH_SHORT).show()
                        mainHandler.postDelayed({ finish() }, 900)
                    } else {
                        mainHandler.postDelayed({ renderIdleState() }, 1_200)
                    }
                }
            }.onFailure { error ->
                mainHandler.post {
                    renderIdleState()
                    statusText.text = if (error is TransferCancelledException) "Transfer cancelled" else "Send failed: ${error.userMessage()}"
                    primaryButton.text = "Retry"
                }
            }
            preparedItems.forEach { it.temporaryFile?.delete() }
        }
    }

    private fun showBusy(message: String) {
        isBusy = true
        receiverText.text = pairingStore.load()?.let { "Sending to ${it.name}" } ?: "Pairing Mac"
        statusText.text = message
        progressBar.visibility = View.VISIBLE
        progressBar.progress = 0
        primaryButton.isEnabled = false
        secondaryButton.visibility = View.VISIBLE
        secondaryButton.isEnabled = true
        secondaryButton.text = "Cancel"
    }

    private fun readSharedUris(intent: Intent) {
        isShareFlow = intent.action == Intent.ACTION_SEND || intent.action == Intent.ACTION_SEND_MULTIPLE
        pendingUris = when (intent.action) {
            Intent.ACTION_SEND -> getSingleUri(intent)?.let(::listOf).orEmpty()
            Intent.ACTION_SEND_MULTIPLE -> getMultipleUris(intent)
            else -> emptyList()
        }
    }

    @Suppress("DEPRECATION")
    private fun getSingleUri(intent: Intent): Uri? = if (Build.VERSION.SDK_INT >= 33) {
        intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
    } else {
        intent.getParcelableExtra(Intent.EXTRA_STREAM)
    }

    @Suppress("DEPRECATION")
    private fun getMultipleUris(intent: Intent): List<Uri> = if (Build.VERSION.SDK_INT >= 33) {
        intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java).orEmpty()
    } else {
        intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM).orEmpty()
    }

    private fun Throwable.userMessage(): String = localizedMessage?.takeIf { it.isNotBlank() } ?: javaClass.simpleName
}
