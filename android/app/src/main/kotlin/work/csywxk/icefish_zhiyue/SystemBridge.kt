package work.csywxk.icefish_zhiyue

import android.app.Activity
import android.app.ActivityManager
import android.content.ComponentCallbacks2
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Parcelable
import android.provider.OpenableColumns
import android.util.DisplayMetrics
import android.view.Display
import android.view.Surface
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Platform facts the Rust core and the UI need on Android:
 *
 *  - `nativeLibraryDir`: where `libpdfium.so` lives. `std::env::current_exe()`
 *    returns the zygote's `app_process` on Android, so the Rust pdfium loader
 *    cannot find its library by walking up from the executable; the Dart layer
 *    passes this path down instead.
 *  - `availableProcessors` / `memoryClass`: used to size the OCR thread pool.
 *  - `onTrimMemory`: forwarded to Dart so page bitmap caches can be dropped
 *    before the OS kills the process.
 *  - `setKeepScreenOn`: keeps the display awake while reading.
 *  - `displayMetrics`: the active display's logical geometry and physical
 *    panel size for physical-paper calibration.
 *  - `takeIncomingFiles`: files delivered by ACTION_VIEW / ACTION_SEND,
 *    copied into the app cache dir by [captureIntent].
 */
class SystemBridge(
    private val messenger: BinaryMessenger,
    private val context: Context,
    private val activity: Activity?,
) {
    private val channel = MethodChannel(messenger, CHANNEL)

    companion object {
        private const val CHANNEL = "rbwa/system"

        /** Files handed to us before Dart was ready (cold start). */
        private val pendingIncoming = mutableListOf<String>()

        /** Records the paths carried by [intent], if any. */
        fun captureIntent(context: Context, intent: Intent?) {
            if (intent == null) return
            val uri: Uri? = when (intent.action) {
                Intent.ACTION_VIEW -> intent.data
                Intent.ACTION_SEND -> {
                    @Suppress("DEPRECATION")
                    val extra: Parcelable? =
                        intent.getParcelableExtra(Intent.EXTRA_STREAM)
                    extra as? Uri
                }
                else -> null
            }
            if (uri == null) return
            copyToCache(context, uri)?.let { pendingIncoming.add(it) }
        }

        /**
         * Streams a content:// URI into `cacheDir/incoming/`. The reader
         * imports from a real file path; content URIs are not seekable files
         * and the permission grant does not outlive the activity.
         */
        private fun copyToCache(context: Context, uri: Uri): String? = try {
            val dir = File(context.cacheDir, "incoming").apply { mkdirs() }
            val name = displayName(context, uri) ?: "incoming_${System.currentTimeMillis()}"
            val dest = File(dir, name)
            context.contentResolver.openInputStream(uri)?.use { input ->
                dest.outputStream().use { output -> input.copyTo(output) }
            }
            if (dest.isFile && dest.length() > 0) dest.absolutePath else null
        } catch (_: Throwable) {
            null
        }

        private fun displayName(context: Context, uri: Uri): String? = try {
            context.contentResolver.query(uri, null, null, null, null)?.use { c ->
                val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0 && c.moveToFirst()) c.getString(idx) else null
            }
        } catch (_: Throwable) {
            null
        }
    }

    fun register() {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "info" -> result.success(infoMap())
                "setKeepScreenOn" -> {
                    val on = call.argument<Boolean>("on") ?: false
                    if (on) {
                        activity?.window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        activity?.window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(true)
                }
                "displayMetrics" -> {
                    val metrics = try {
                        displayMetricsMap()
                    } catch (_: Throwable) {
                        emptyMap<String, Any?>()
                    }
                    result.success(metrics)
                }
                "takeIncomingFiles" -> {
                    val files = pendingIncoming.toList()
                    pendingIncoming.clear()
                    result.success(files)
                }
                "setSystemUiMode" -> {
                    val immersive = call.argument<Boolean>("immersive") ?: false
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun currentDisplay(): Display? {
        val act = activity ?: return null
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            act.display
        } else {
            @Suppress("DEPRECATION")
            act.windowManager.defaultDisplay
        }
    }

    /**
     * Logical and physical geometry of the display hosting this activity.
     *
     * `getRealMetrics` describes the full display in its current rotation.
     * `xdpi`/`ydpi` are the panel's axis densities, so swap them for 90/270
     * degrees before pairing them with the current width/height.
     */
    private fun displayMetricsMap(): Map<String, Any?> {
        val display = currentDisplay() ?: return emptyMap()
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        display.getRealMetrics(metrics)
        val density = metrics.density.toDouble()
        if (!density.isFinite() ||
            density <= 0.0 ||
            metrics.widthPixels <= 0 ||
            metrics.heightPixels <= 0
        ) {
            return emptyMap()
        }
        val rotated = display.rotation == Surface.ROTATION_90 ||
            display.rotation == Surface.ROTATION_270
        val widthDpi = (if (rotated) metrics.ydpi else metrics.xdpi).toDouble()
        val heightDpi = (if (rotated) metrics.xdpi else metrics.ydpi).toDouble()
        val result = mutableMapOf<String, Any?>(
            "logicalWidth" to metrics.widthPixels / density,
            "logicalHeight" to metrics.heightPixels / density,
            "manufacturer" to Build.MANUFACTURER,
            "model" to Build.MODEL,
        )
        if (widthDpi.isFinite() && widthDpi > 0.0) {
            result["physicalWidthMm"] = metrics.widthPixels / widthDpi * 25.4
        }
        if (heightDpi.isFinite() && heightDpi > 0.0) {
            result["physicalHeightMm"] = metrics.heightPixels / heightDpi * 25.4
        }
        return result
    }

    private fun infoMap(): Map<String, Any?> {
        val activityManager =
            context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        val memoryInfo = ActivityManager.MemoryInfo()
        activityManager?.getMemoryInfo(memoryInfo)
        return mapOf(
            "nativeLibraryDir" to context.applicationInfo.nativeLibraryDir,
            "filesDir" to context.filesDir.absolutePath,
            "cacheDir" to context.cacheDir.absolutePath,
            "availableProcessors" to Runtime.getRuntime().availableProcessors(),
            "isLowRamDevice" to (activityManager?.isLowRamDevice ?: false),
            "totalRamBytes" to memoryInfo.totalMem,
            "availRamBytes" to memoryInfo.availMem,
            "lowMemory" to memoryInfo.lowMemory,
        )
    }

    /** Called by the Flutter engine's host activity on `onTrimMemory`. */
    fun onTrimMemory(level: Int) {
        if (level >= ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW) {
            channel.invokeMethod("onTrimMemory", mapOf("level" to level))
        }
    }
}
