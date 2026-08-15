package io.github.aiashao.tinyferry

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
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
    private lateinit var receiveButton: Button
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

    private val storagePermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) {
            pairingStore.load()?.let(::startReceiving)
        } else {
            statusText.text = "需要存储权限才能保存 Mac 文件"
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
            text = "手机与 Mac 局域网互传"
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
        receiveButton = Button(this).apply {
            isAllCaps = false
            text = "接收 Mac 文件"
            setOnClickListener { handleReceiveAction() }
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
        container.addView(receiveButton, fullWidth)
        container.addView(secondaryButton, fullWidth)

        val scroll = ScrollView(this).apply { addView(container) }
        setContentView(scroll)
    }

    private fun renderIdleState() {
        val receiver = pairingStore.load()
        cancelled.set(false)
        isBusy = false
        progressBar.visibility = View.GONE
        receiverText.text = receiver?.let { "已配对 ${it.name}" } ?: "尚未配对 Mac"

        if (pendingUris.isNotEmpty()) {
            statusText.text = if (receiver == null) {
                "发送前，请扫描 Mac 上 TinyFerry 显示的二维码。"
            } else {
                "${pendingUris.size} 个文件等待发送"
            }
            primaryButton.text = if (receiver == null) "扫描 Mac 二维码" else "立即发送"
            receiveButton.visibility = View.GONE
            secondaryButton.text = "取消"
        } else {
            statusText.text = if (receiver == null) {
                "在 Mac 上打开 TinyFerry，然后扫描配对码。"
            } else {
                "可以选择文件发送到 Mac，也可接收 Mac 的待发送文件。"
            }
            primaryButton.text = if (receiver == null) "扫描 Mac 二维码" else "选择文件发送"
            receiveButton.visibility = if (receiver == null) View.GONE else View.VISIBLE
            secondaryButton.text = if (receiver == null) "" else "配对其他 Mac"
            secondaryButton.visibility = if (receiver == null) View.GONE else View.VISIBLE
        }
        primaryButton.isEnabled = true
        receiveButton.isEnabled = true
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
            statusText.text = "正在取消…"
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

    private fun handleReceiveAction() {
        val receiver = pairingStore.load() ?: return
        if (Build.VERSION.SDK_INT <= 28 && checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
            storagePermission.launch(Manifest.permission.WRITE_EXTERNAL_STORAGE)
            return
        }
        startReceiving(receiver)
    }

    private fun startReceiving(receiver: PairedReceiver) {
        cancelled.set(false)
        showBusy("正在查找待接收文件…")
        receiverText.text = "正在从 ${receiver.name} 接收"
        executor.execute {
            val macReceiver = MacReceiver(this)
            runCatching {
                val files = macReceiver.list(receiver)
                if (files.isEmpty()) return@runCatching 0
                macReceiver.receiveAll(
                    receiver = receiver,
                    files = files,
                    cancelled = cancelled,
                    onFile = { index, total, name ->
                        mainHandler.post { statusText.text = "正在接收 $index/$total：$name" }
                    },
                    onProgress = { received, total ->
                        val progress = ((received.toDouble() / total) * 1_000).roundToInt().coerceIn(0, 1_000)
                        mainHandler.post { progressBar.progress = progress }
                    },
                )
                files.size
            }.onSuccess { count ->
                mainHandler.post {
                    if (count == 0) {
                        renderIdleState()
                        statusText.text = "Mac 当前没有待接收文件"
                    } else {
                        progressBar.progress = 1_000
                        statusText.text = "已从 ${receiver.name} 接收 $count 个文件"
                        Toast.makeText(this, "已接收 $count 个文件", Toast.LENGTH_SHORT).show()
                        mainHandler.postDelayed({ renderIdleState() }, 1_500)
                    }
                }
            }.onFailure { error ->
                mainHandler.post {
                    renderIdleState()
                    statusText.text = if (error is TransferCancelledException) "已取消传输" else "接收失败：${error.userMessage()}"
                }
            }
        }
    }

    private fun launchScanner() {
        val options = ScanOptions()
            .setDesiredBarcodeFormats(ScanOptions.QR_CODE)
            .setPrompt("扫描 Mac 上的 TinyFerry 配对码")
            .setBeepEnabled(false)
            .setOrientationLocked(false)
        options.addExtra(Intents.Scan.SCAN_TYPE, Intents.Scan.MIXED_SCAN)
        scanner.launch(options)
    }

    private fun pairWithPayload(value: String) {
        val receiver = runCatching { PairedReceiver.parse(value) }.getOrElse {
            Toast.makeText(this, "这不是有效的 TinyFerry 配对码。", Toast.LENGTH_LONG).show()
            return
        }

        cancelled.set(false)
        showBusy("正在检查 ${receiver.name}…")
        executor.execute {
            runCatching { FileSender(this).checkReceiver(receiver) }
                .onSuccess {
                    if (cancelled.get()) {
                        mainHandler.post { renderIdleState() }
                        return@onSuccess
                    }
                    pairingStore.save(receiver)
                    mainHandler.post {
                        Toast.makeText(this, "已配对 ${receiver.name}", Toast.LENGTH_SHORT).show()
                        renderIdleState()
                        if (pendingUris.isNotEmpty()) startTransfer(receiver)
                    }
                }
                .onFailure { error ->
                    mainHandler.post {
                        renderIdleState()
                        statusText.text = "无法连接 ${receiver.name}：${error.userMessage()}"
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
        showBusy("正在准备文件…")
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
                    mainHandler.post { statusText.text = "正在发送 ${index + 1}/${items.size}：${item.displayName}" }
                    sender.upload(receiver, item, cancelled) { fileBytes ->
                        val progress = (((base + fileBytes).toDouble() / totalBytes) * 1_000).roundToInt().coerceIn(0, 1_000)
                        mainHandler.post { progressBar.progress = progress }
                    }
                    completedBytes += item.size
                }
            }.onSuccess {
                mainHandler.post {
                    progressBar.progress = 1_000
                    statusText.text = "已向 ${receiver.name} 发送 ${uris.size} 个文件"
                    pendingUris = emptyList()
                    if (isShareFlow) {
                        Toast.makeText(this, "已发送到 ${receiver.name}", Toast.LENGTH_SHORT).show()
                        mainHandler.postDelayed({ finish() }, 900)
                    } else {
                        mainHandler.postDelayed({ renderIdleState() }, 1_200)
                    }
                }
            }.onFailure { error ->
                mainHandler.post {
                    renderIdleState()
                    statusText.text = if (error is TransferCancelledException) "已取消传输" else "发送失败：${error.userMessage()}"
                    primaryButton.text = "重试"
                }
            }
            preparedItems.forEach { it.temporaryFile?.delete() }
        }
    }

    private fun showBusy(message: String) {
        isBusy = true
        receiverText.text = pairingStore.load()?.let { "正在发送到 ${it.name}" } ?: "正在配对 Mac"
        statusText.text = message
        progressBar.visibility = View.VISIBLE
        progressBar.progress = 0
        primaryButton.isEnabled = false
        receiveButton.visibility = View.GONE
        secondaryButton.visibility = View.VISIBLE
        secondaryButton.isEnabled = true
        secondaryButton.text = "取消"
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
