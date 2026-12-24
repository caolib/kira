package io.github.caolib.kira

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class NovelTtsMediaChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, CHANNEL_NAME)

    init {
        channel.setMethodCallHandler(this)
        activeChannel = channel
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "update" -> {
                val title = call.argument<String>("title") ?: "轻小说听书"
                val subtitle = call.argument<String>("subtitle") ?: ""
                val playing = call.argument<Boolean>("playing") ?: false
                val intent = Intent(context, NovelTtsMediaService::class.java).apply {
                    action = NovelTtsMediaService.ACTION_UPDATE
                    putExtra(NovelTtsMediaService.EXTRA_TITLE, title)
                    putExtra(NovelTtsMediaService.EXTRA_SUBTITLE, subtitle)
                    putExtra(NovelTtsMediaService.EXTRA_PLAYING, playing)
                }
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        context.startForegroundService(intent)
                    } else {
                        context.startService(intent)
                    }
                    result.success(null)
                } catch (e: Exception) {
                    result.error("TTS_MEDIA_START_FAILED", e.message, null)
                }
            }
            "stop" -> {
                context.stopService(Intent(context, NovelTtsMediaService::class.java))
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun close() {
        if (activeChannel === channel) {
            activeChannel = null
        }
        channel.setMethodCallHandler(null)
        context.stopService(Intent(context, NovelTtsMediaService::class.java))
    }

    companion object {
        private const val CHANNEL_NAME = "io.github.caolib.kira/novel_tts_media"
        private val mainHandler = Handler(Looper.getMainLooper())

        @Volatile
        private var activeChannel: MethodChannel? = null

        fun dispatchAction(action: String) {
            mainHandler.post {
                activeChannel?.invokeMethod("action", action)
            }
        }
    }
}
