package io.github.caolib.kira

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Log
import android.view.Display
import android.view.KeyEvent
import android.view.WindowManager
import androidx.annotation.RequiresApi
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.zip.GZIPInputStream

class MainActivity : FlutterActivity() {
    private var volumeChannel: MethodChannel? = null
    private var hlsChannel: MethodChannel? = null
    private var displayModeChannel: MethodChannel? = null
    private var iconChannel: MethodChannel? = null
    private var installChannel: MethodChannel? = null
    private var epubSourceChannel: EpubSourceChannel? = null
    private var folderOpenerChannel: FolderOpenerChannel? = null
    private var novelTtsMediaChannel: NovelTtsMediaChannel? = null
    private var interceptVolume = false

    override fun getInitialRoute(): String? =
        if (EpubSourceChannel.isIncoming(intent)) "/" else super.getInitialRoute()

    override fun onNewIntent(intent: Intent) {
        if (EpubSourceChannel.isIncoming(intent)) {
            // A document is input data, not a Flutter deep-link route.
            epubSourceChannel?.enqueue(intent)
        } else {
            super.onNewIntent(intent)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        epubSourceChannel?.close()
        epubSourceChannel = null
        folderOpenerChannel?.close()
        folderOpenerChannel = null
        novelTtsMediaChannel?.close()
        novelTtsMediaChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (epubSourceChannel?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    companion object {
        private const val TAG = "KiraMainActivity"
        private val LAUNCHER_ALIASES = listOf(
            ".LauncherDefault",
            ".LauncherAlt1",
            ".LauncherInk",
        )
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) epubSourceChannel?.enqueue(intent)
        window.statusBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
        }
        allowDisplayCutout()
    }

    private fun allowDisplayCutout() {
        // 背景始终覆盖短边刘海区，横屏向左/向右都不留系统黑边。
        // 文字与控件由 Flutter 安全区避让，不随阅读器进出改变窗口边界。
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes = window.attributes.apply {
                layoutInDisplayCutoutMode =
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        BackupCryptoChannel.configure(flutterEngine)
        epubSourceChannel = EpubSourceChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        folderOpenerChannel = FolderOpenerChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        novelTtsMediaChannel = NovelTtsMediaChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        volumeChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "io.github.caolib.kira/volume"
        )
        volumeChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "enable" -> {
                    interceptVolume = true
                    result.success(null)
                }
                "disable" -> {
                    interceptVolume = false
                    result.success(null)
                }
                "enableImmersive", "disableImmersive" -> {
                    // 保留阅读器通道入口，但普通页面也允许背景覆盖刘海区。
                    allowDisplayCutout()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        hlsChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "io.github.caolib.kira/hls"
        )
        hlsChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "fetch" -> {
                    val url = call.argument<String>("url")
                    val headers = call.argument<Map<String, String>>("headers") ?: emptyMap()
                    val range = call.argument<String>("range")
                    if (url.isNullOrEmpty()) {
                        result.error("bad_request", "Missing url", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val response = fetchHlsWithRetry(url, headers, range)
                            runOnUiThread { result.success(response) }
                        } catch (e: Exception) {
                            runOnUiThread {
                                result.error(
                                    "fetch_failed",
                                    "${e.javaClass.simpleName}: ${e.message}",
                                    null
                                )
                            }
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }

        displayModeChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "io.github.caolib.kira/display_mode"
        )
        displayModeChannel?.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "setPreferredRefreshRate" -> {
                        val refreshRate = call.argument<Number>("refreshRate")?.toFloat() ?: 0f
                        setWindowPreferredRefreshRate(refreshRate)
                        result.success(null)
                    }
                    "getSupportedRefreshRates" -> result.success(getSupportedRefreshRates())
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                Log.w(TAG, "Display mode request failed: ${call.method}", e)
                result.error("display_mode_unavailable", "${e.javaClass.simpleName}: ${e.message}", null)
            } catch (e: LinkageError) {
                // Missing framework APIs are Errors, not Exceptions; return to Dart's fallback.
                Log.w(TAG, "Display mode API unavailable: ${call.method}", e)
                result.error("display_mode_unavailable", "${e.javaClass.simpleName}: ${e.message}", null)
            }
        }

        iconChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "io.github.caolib.kira/app_icon"
        )
        iconChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "setAppIcon" -> {
                    val index = call.argument<Int>("index") ?: 0
                    setAppIcon(index)
                    result.success(null)
                }
                "getAppIconIndex" -> {
                    val index = getCurrentIconIndex()
                    // 升级前已经选过备用入口的设备也要同步下次冷启动的主题。
                    syncSplashTheme(index)
                    result.success(index)
                }
                "usesSystemSplash" -> result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.S)
                else -> result.notImplemented()
            }
        }

        installChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "io.github.caolib.kira/install_apk"
        )
        installChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "installApk" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrEmpty()) {
                        result.error("bad_request", "Missing path", null)
                        return@setMethodCallHandler
                    }
                    try {
                        installApk(path)
                        result.success(null)
                    } catch (e: Exception) {
                        Log.e(TAG, "installApk failed", e)
                        result.error(
                            "install_failed",
                            "${e.javaClass.simpleName}: ${e.message}",
                            null
                        )
                    }
                }
                "canRequestInstallPackages" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        result.success(packageManager.canRequestPackageInstalls())
                    } else {
                        result.success(true)
                    }
                }
                "openInstallPermissionSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:$packageName")
                        ).apply {
                            flags = Intent.FLAG_ACTIVITY_NEW_TASK
                        }
                        startActivity(intent)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun installApk(path: String) {
        val file = File(path)
        if (!file.exists()) {
            throw IllegalArgumentException("APK file not found: $path")
        }
        val authority = "$packageName.fileprovider"
        val uri = FileProvider.getUriForFile(this, authority, file)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }

    private fun setWindowPreferredRefreshRate(refreshRate: Float) {
        val nextRefreshRate = if (refreshRate > 0f) refreshRate else 0f
        window.attributes = window.attributes.apply {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                preferredDisplayModeId = 0
            }
            preferredRefreshRate = nextRefreshRate
        }
    }

    /**
     * Every refresh rate the display can be driven at: all supported modes,
     * the active mode, and each mode's alternative refresh rates. The
     * alternatives matter on VRR panels whose getSupportedModes() comes back
     * empty or incomplete when seamless refresh rate switching is in effect.
     */
    private fun getSupportedRefreshRates(): List<Double> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return emptyList()
        return collectSupportedRefreshRates()
    }

    @RequiresApi(api = Build.VERSION_CODES.M)
    private fun collectSupportedRefreshRates(): List<Double> {
        val display = currentDisplay()
        val rates = sortedSetOf<Double>()
        for (mode in display.supportedModes) {
            rates.add(mode.refreshRate.toDouble())
            // Alternative rates were added in Android 12; ordinary modes work on older devices.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                mode.alternativeRefreshRates?.forEach { rates.add(it.toDouble()) }
            }
        }
        val active = display.mode
        rates.add(active.refreshRate.toDouble())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            active.alternativeRefreshRates?.forEach { rates.add(it.toDouble()) }
        }
        return rates.toList()
    }

    @Suppress("DEPRECATION")
    private fun currentDisplay(): Display =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display
        } else {
            windowManager.defaultDisplay
        }

    private fun launcher(index: Int) =
        ComponentName(packageName, packageName + LAUNCHER_ALIASES[index])

    private fun setAppIcon(index: Int) {
        require(index in LAUNCHER_ALIASES.indices)
        val pm = packageManager
        val enable = PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        val disable = PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        val flags = PackageManager.DONT_KILL_APP
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.setComponentEnabledSettings(LAUNCHER_ALIASES.indices.map { i ->
                PackageManager.ComponentEnabledSetting(
                    launcher(i), if (i == index) enable else disable, flags,
                )
            })
        } else {
            // 旧系统没有批量接口，先启用目标入口，避免短暂丢失全部启动入口。
            pm.setComponentEnabledSetting(launcher(index), enable, flags)
            for (i in LAUNCHER_ALIASES.indices) {
                if (i != index) pm.setComponentEnabledSetting(launcher(i), disable, flags)
            }
        }
        syncSplashTheme(index)
    }

    private fun syncSplashTheme(index: Int) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        // activity-alias 不能覆写 MainActivity 的主题。系统按应用保存此设置，
        // 下次从深链、文件管理器或桌面冷启动时均生效。
        splashScreen.setSplashScreenTheme(when (index) {
            1 -> R.style.LaunchTheme_Alt1
            2 -> R.style.LaunchTheme_Ink
            else -> android.content.res.Resources.ID_NULL
        })
    }

    private fun getCurrentIconIndex(): Int = LAUNCHER_ALIASES.indices.firstOrNull { i ->
        when (packageManager.getComponentEnabledSetting(launcher(i))) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> i == 0
            else -> false
        }
    } ?: 0

    private fun fetchHlsWithRetry(
        url: String,
        headers: Map<String, String>,
        range: String?
    ): Map<String, Any?> {
        var lastError: Exception? = null
        for (attempt in 1..3) {
            try {
                return fetchHls(url, headers, range)
            } catch (e: Exception) {
                lastError = e
                if (attempt < 3) {
                    Thread.sleep((250L * attempt))
                }
            }
        }
        throw lastError ?: IllegalStateException("HLS fetch failed")
    }

    private fun fetchHls(
        url: String,
        headers: Map<String, String>,
        range: String?
    ): Map<String, Any?> {
        val connection = (URL(url).openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = 10000
            readTimeout = 20000
            instanceFollowRedirects = true
            useCaches = false
            headers.forEach { (key, value) -> setRequestProperty(key, value) }
            if (!range.isNullOrEmpty()) {
                setRequestProperty("Range", range)
            }
        }

        try {
            val statusCode = connection.responseCode
            val rawStream = if (statusCode >= 400) {
                connection.errorStream
            } else {
                connection.inputStream
            }
            val body = if (rawStream == null) {
                ByteArray(0)
            } else {
                val inputStream = if (connection.contentEncoding.equals("gzip", ignoreCase = true)) {
                    GZIPInputStream(rawStream)
                } else {
                    rawStream
                }
                inputStream.use { stream ->
                    val buffer = ByteArray(64 * 1024)
                    val output = ByteArrayOutputStream()
                    while (true) {
                        val read = stream.read(buffer)
                        if (read < 0) break
                        output.write(buffer, 0, read)
                    }
                    output.toByteArray()
                }
            }

            return mapOf(
                "statusCode" to statusCode,
                "contentType" to connection.contentType,
                "contentLength" to body.size,
                "acceptRanges" to connection.getHeaderField("Accept-Ranges"),
                "contentRange" to connection.getHeaderField("Content-Range"),
                "body" to body
            )
        } finally {
            connection.disconnect()
        }
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (interceptVolume) {
            when (keyCode) {
                KeyEvent.KEYCODE_VOLUME_UP -> {
                    volumeChannel?.invokeMethod("volumeUp", null)
                    return true
                }
                KeyEvent.KEYCODE_VOLUME_DOWN -> {
                    volumeChannel?.invokeMethod("volumeDown", null)
                    return true
                }
            }
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent?): Boolean {
        if (interceptVolume &&
            (keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN)
        ) {
            return true
        }
        return super.onKeyUp(keyCode, event)
    }
}
