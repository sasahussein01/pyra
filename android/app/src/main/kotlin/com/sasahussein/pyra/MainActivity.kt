package com.sasahussein.pyra

import android.app.Activity
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.provider.OpenableColumns
import java.io.ByteArrayOutputStream
import android.os.Handler
import android.os.Looper
import com.chaquo.python.PyObject
import com.chaquo.python.Python
import com.chaquo.python.android.AndroidPlatform
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * The one bridge between Python and Dart.
 *
 * Python calls into it through Chaquopy (`jclass("...PyraBridge")`), so the
 * runtime never needs to know anything about Flutter. Everything that can
 * block (starting CPython, running code, downloading a wheel) happens on a
 * worker thread; only the event sink touches the main thread.
 */
object PyraBridge {
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    var sink: EventChannel.EventSink? = null

    /**
     * Where the Tk surface sits on the screen, in pixels. Tk reports widget
     * positions relative to its own surface, so anything tapping a Tk widget
     * from outside (a capture, an automated test) needs this to aim.
     */
    @Volatile
    var tkSurfaceTop: Int = 0

    @Volatile
    var tkSurfaceLeft: Int = 0

    private val inputs = ConcurrentHashMap<String, ArrayBlockingQueue<String>>()

    private fun send(map: Map<String, Any?>) {
        main.post { sink?.success(map) }
    }

    /** A line of output, or a pip progress line. */
    @JvmStatic
    fun emit(runId: String, stream: String, text: String) {
        send(mapOf("type" to "output", "runId" to runId, "stream" to stream, "text" to text))
    }

    /** A structured event: run finished, pip finished, and so on. */
    @JvmStatic
    fun event(runId: String, kind: String, json: String) {
        send(mapOf("type" to kind, "runId" to runId, "data" to json))
    }

    /** Where the app is, for starting the Tk activity. */
    @Volatile
    var context: android.content.Context? = null

    /**
     * A render instruction from the Python Tk layer.
     *
     * With the Tk renderer on it goes to real Tk, which draws it; otherwise it
     * goes to Flutter, which draws a look-alike. The Python side never knows.
     */
    @JvmStatic
    fun tkEmit(json: String) {
        if (TkHost.wanted && TkActivity.renderer != "App fallback") {
            TkHost.push(json)
            if (!TkHost.active) {
                context?.let { TkHost.start(it) }
            }
            return
        }
        send(mapOf("type" to "tk", "runId" to "tk", "text" to json))
    }

    /** Blocks the Python thread until Dart hands over a line of stdin. */
    @JvmStatic
    fun requestInput(runId: String, prompt: String): String {
        val queue = inputs.getOrPut(runId) { ArrayBlockingQueue(1) }
        send(mapOf("type" to "stdin_request", "runId" to runId, "prompt" to prompt))
        val line = queue.poll(600, TimeUnit.SECONDS)
        if (line == null) throw RuntimeException("input() waited too long")
        return line
    }

    fun provideInput(runId: String, text: String) {
        inputs.getOrPut(runId) { ArrayBlockingQueue(1) }.offer(text)
    }
}

class MainActivity : FlutterActivity() {
    private val python = Executors.newSingleThreadExecutor()
    private val sidecar = Executors.newFixedThreadPool(2)

    @Volatile
    private var runtime: PyObject? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        PyraBridge.context = applicationContext
        // CI asks for the Tk renderer with an intent extra, so a capture can
        // show the same script drawn by Tk.
        if (intent?.getStringExtra("tkrenderer") == "1") {
            TkHost.wanted = true
        }

        // Which renderer draws tkinter windows: real Tk, or the app's own.
        MethodChannel(messenger, "pyra/tk").setMethodCallHandler { call, result ->
            when (call.method) {
                "get" -> result.success(TkHost.wanted)
                "set" -> {
                    TkHost.wanted = call.arguments as Boolean
                    result.success(TkHost.wanted)
                }
                "which" -> result.success(
                    when {
                        TkHost.active -> "Tk"
                        TkHost.wanted -> TkActivity.renderer
                        else -> "App"
                    }
                )
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "pyra/events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    PyraBridge.sink = events
                }

                override fun onCancel(arguments: Any?) {
                    PyraBridge.sink = null
                }
            }
        )

        MethodChannel(messenger, "pyra/python").setMethodCallHandler { call, result ->
            try {
                dispatch(call, result)
            } catch (e: Exception) {
                result.error("pyra_action", e.message ?: "Action failed", null)
            }
        }
    }

    private fun module(): PyObject {
        runtime?.let { return it }
        synchronized(this) {
            runtime?.let { return it }
            if (!Python.isStarted()) Python.start(AndroidPlatform(applicationContext))
            val mod = Python.getInstance().getModule("pyra.runtime")
            mod.callAttr(
                "configure",
                filesDir.absolutePath,
                cacheDir.absolutePath,
                "3.12",
                applicationInfo.nativeLibraryDir
            )
            runtime = mod
            return mod
        }
    }

    /** The Tk layer lives in its own module, not in pyra.runtime. */
    private fun tkModule(): PyObject = Python.getInstance().getModule("tkinter")

    private data class DocumentAction(val result: MethodChannel.Result, val content: String?)
    private var documentAction: DocumentAction? = null
    private val documentCode = 1703

    private fun chooseDocument(call: MethodCall, result: MethodChannel.Result) {
        check(documentAction == null) { "A file picker is already open" }
        val exporting = call.method == "exportScript"
        val action = Intent(if (exporting) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = if (exporting) "text/x-python" else "*/*"
            if (exporting) putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: "script.py")
        }
        documentAction = DocumentAction(result, if (exporting) call.argument<String>("content") ?: "" else null)
        try {
            startActivityForResult(action, documentCode)
        } catch (e: Exception) {
            documentAction = null
            throw e
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != documentCode) return
        val action = documentAction ?: return
        documentAction = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            action.result.success(null)
            return
        }
        python.execute {
            try {
                val answer: Any = if (action.content != null) {
                    val out = contentResolver.openOutputStream(uri, "w") ?: error("Could not open destination")
                    out.use { it.write(action.content.toByteArray(Charsets.UTF_8)) }
                    true
                } else {
                    val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                        ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: "imported.py"
                    require(name.endsWith(".py", ignoreCase = true)) { "Choose a Python (.py) script" }
                    val input = contentResolver.openInputStream(uri) ?: error("Could not open selected file")
                    val contents = ByteArrayOutputStream()
                    input.use {
                        val buf = ByteArray(8192)
                        while (true) {
                            val n = it.read(buf)
                            if (n < 0) break
                            require(contents.size() + n <= 1024 * 1024) { "Scripts must be 1 MB or smaller" }
                            contents.write(buf, 0, n)
                        }
                    }
                    val text = Charsets.UTF_8.newDecoder().decode(java.nio.ByteBuffer.wrap(contents.toByteArray())).toString()
                    mapOf("name" to name.substringAfterLast('/').substringAfterLast('\\'), "content" to text)
                }
                runOnUiThread { action.result.success(answer) }
            } catch (e: Exception) {
                runOnUiThread { action.result.error("document_error", e.message ?: "File action failed", null) }
            }
        }
    }

    private fun scriptsDir(): File = File(filesDir, "scripts").apply { mkdirs() }

    private fun dispatch(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            // Cheap, no Python needed.
            "files" -> result.success(listScripts())
            "readFile" -> result.success(readScript(call.argument<String>("name") ?: ""))
            "writeFile" -> {
                writeScript(call.argument<String>("name") ?: "", call.argument<String>("content") ?: "")
                result.success(true)
            }
            "importScript", "exportScript" -> chooseDocument(call, result)
            "appInfo" -> {
                val info = packageManager.getPackageInfo(packageName, 0)
                @Suppress("DEPRECATION")
                val versionCode = if (android.os.Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
                result.success(mapOf("version" to info.versionName, "build" to versionCode.toString()))
            }
            "openDeshaTelegram" -> {
                val telegram = Intent(Intent.ACTION_VIEW, android.net.Uri.parse("tg://resolve?domain=Mostafa_Desha1"))
                try {
                    startActivity(telegram)
                } catch (_: android.content.ActivityNotFoundException) {
                    startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse("https://t.me/Mostafa_Desha1")))
                }
                result.success(true)
            }
            "browseFiles" -> result.success(browseScripts(call.argument<String>("folder") ?: ""))
            "createFolder" -> {
                val target = scriptPath(call.argument<String>("name") ?: "")
                check(target.mkdir()) { "Could not create folder or the name is already in use" }
                result.success(true)
            }
            "createFile" -> {
                val target = scriptPath(call.argument<String>("name") ?: "")
                check(target.createNewFile()) { "That name is already in use" }
                target.writeText(call.argument<String>("content") ?: "")
                result.success(true)
            }
            "deleteFile" -> {
                val target = scriptPath(call.argument<String>("name") ?: "")
                check(target.delete()) { "Could not delete. Folders must be empty." }
                result.success(true)
            }
            "renameFile" -> {
                val from = scriptPath(call.argument<String>("from") ?: "")
                val to = scriptPath(call.argument<String>("to") ?: "")
                check(!to.exists()) { "That name is already in use" }
                check(from.renameTo(to)) { "Could not rename" }
                result.success(true)
            }
            "duplicateFile" -> {
                val from = scriptPath(call.argument<String>("from") ?: "")
                val to = scriptPath(call.argument<String>("to") ?: "")
                check(from.isFile) { "File not found" }
                from.copyTo(to, overwrite = false)
                result.success(true)
            }
            // Lets CI open a screen deterministically instead of tapping.
            "nativeProbe" -> {
                if (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0 &&
                    intent?.getStringExtra("screen") == "nativeprobe") {
                    val next = Intent(this, TkActivity::class.java).putExtra("nativeProbe", true)
                    startActivity(next)
                }
                result.success(true)
            }
            "initialScreen" -> result.success(intent?.getStringExtra("screen") ?: "")
            "initialFile" -> result.success(intent?.getStringExtra("file") ?: "")
            "sheetArg" -> result.success(intent?.getStringExtra("sheet") ?: "")
            "demoArg" -> result.success(intent?.getStringExtra("demo") ?: "")
            "mcpCode" -> result.success(intent?.getStringExtra("mcpcode") ?: "")
            "settings" -> result.success(readSettings())
            "saveSettings" -> {
                File(filesDir, "settings.json").writeText(call.argument<String>("json") ?: "{}")
                result.success(true)
            }
            "input" -> {
                PyraBridge.provideInput(
                    call.argument<String>("runId") ?: "",
                    call.argument<String>("text") ?: ""
                )
                result.success(true)
            }
            "stop" -> {
                val runId = call.argument<String>("runId") ?: ""
                sidecar.execute {
                    try {
                        module().callAttr("request_stop", runId)
                    } catch (t: Throwable) {
                        // Nothing running: the UI stops the spinner either way.
                    }
                }
                result.success(true)
            }
            // Anything below may block: run it off the platform thread.
            else -> python.execute {
                try {
                    val value = when (call.method) {
                        "ready" -> module().callAttr("describe").toString()
                        "run" -> {
                            val code = call.argument<String>("code") ?: ""
                            val name = call.argument<String>("name") ?: "main.py"
                            val runId = call.argument<String>("runId") ?: ""
                            val runtime = module()
                            val wantsTk = TkHost.wanted && runtime.callAttr("needs_native_window", code, name).toBoolean()
                            if (wantsTk && preflightNativeTk(runtime)) {
                                check(TkActivity.pendingRun == null) { "A tkinter run is already starting" }
                                TkActivity.pendingRun = TkActivity.Companion.NativeRun(runId, code, name)
                                runOnUiThread {
                                    try {
                                        startActivity(Intent(this, TkActivity::class.java).putExtra("nativeRun", true))
                                    } catch (e: Exception) {
                                        TkActivity.pendingRun = null
                                        TkActivity.renderer = "App fallback"
                                        python.execute { runtime.callAttr("run", runId, code, name) }
                                    }
                                }
                                "{\"started\":true}"
                            } else {
                                TkActivity.renderer = if (wantsTk) "App fallback" else "App"
                                runtime.callAttr("run", runId, code, name).toString()
                            }
                        }
                        "moduleExports" -> module().callAttr("module_exports", call.argument<String>("name") ?: "").toString()
                        "lint" -> module().callAttr(
                            "lint",
                            call.argument<String>("code") ?: "",
                            call.argument<String>("name") ?: "main.py"
                        ).toString()
                        "format" -> module().callAttr(
                            "format_code",
                            call.argument<String>("code") ?: ""
                        ).toString()
                        "repl" -> module().callAttr(
                            "repl",
                            call.argument<String>("code") ?: ""
                        ).toString()
                        "replReset" -> module().callAttr("repl_reset").toString()
                        "installed" -> module().callAttr("installed").toString()
                        "pypiInfo" -> module().callAttr(
                            "pypi_info",
                            call.argument<String>("name") ?: ""
                        ).toString()
                        "install" -> module().callAttr(
                            "install",
                            call.argument<String>("name") ?: "",
                            call.argument<String>("runId") ?: ""
                        ).toString()
                        "uninstall" -> module().callAttr(
                            "uninstall",
                            call.argument<String>("name") ?: ""
                        ).toString()
                        "selftest" -> module().callAttr("selftest").toString()
                        "tkResend" -> tkModule().callAttr("tk_resend").toString()
                        "tkEvent" -> tkModule().callAttr(
                            "tk_event",
                            call.argument<String>("payload") ?: "{}"
                        ).toString()
                        else -> throw IllegalArgumentException("unknown method ${call.method}")
                    }
                    runOnUiThread { result.success(value) }
                } catch (t: Throwable) {
                    val message = t.message ?: t.toString()
                    runOnUiThread { result.error("python", message, null) }
                }
            }
        }
    }

    private fun scriptPath(name: String, rootAllowed: Boolean = false): File {
        val root = scriptsDir().canonicalFile
        if (rootAllowed && name.isEmpty()) return root
        require(name.isNotBlank() && !name.startsWith('/') && !name.contains('\\') &&
                name.split('/').none { it.isBlank() || it == "." || it == ".." }) {
            "Invalid workspace path"
        }
        val target = File(root, name).canonicalFile
        require(target.path.startsWith(root.path + File.separator)) { "Invalid workspace path" }
        return target
    }

    private fun scriptInfo(f: File, root: File): Map<String, Any?> = mapOf(
        "name" to f.relativeTo(root).invariantSeparatorsPath,
        "size" to if (f.isFile) f.length() else 0,
        "modified" to f.lastModified(),
        "directory" to f.isDirectory,
    )

    private fun browseScripts(folder: String): List<Map<String, Any?>> {
        val root = scriptsDir().canonicalFile
        val dir = scriptPath(folder, rootAllowed = true)
        check(dir.isDirectory) { "Folder not found" }
        return dir.listFiles().orEmpty()
            .filter { it.canonicalPath == it.absolutePath }
            .sortedWith(compareBy<File> { !it.isDirectory }.thenBy { it.name.lowercase() })
            .map { scriptInfo(it, root) }
    }

    private fun listScripts(): List<Map<String, Any?>> {
        val root = scriptsDir().canonicalFile
        return root.walkTopDown().onEnter { it.canonicalPath == it.absolutePath }
            .filter { it.isFile && it.canonicalPath == it.absolutePath && it.extension == "py" }
            .sortedBy { it.path.lowercase() }.map { scriptInfo(it, root) }.toList()
    }

    private fun preflightNativeTk(runtime: PyObject): Boolean {
        if (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0 &&
            intent?.getStringExtra("nativefail") == "1") {
            android.util.Log.i("pyra-native-tk", "Test loader refusal, using App fallback")
            return false
        }
        return try {
            runtime.callAttr("native_extension_available").toBoolean()
        } catch (e: Exception) {
            android.util.Log.w("pyra-native-tk", "Native extension unavailable, using fallback", e)
            false
        }
    }


    private fun readScript(name: String): String {
        val f = scriptPath(name)
        return if (f.isFile) f.readText() else ""
    }

    private fun writeScript(name: String, content: String) {
        scriptPath(name).writeText(content)
    }

    private fun readSettings(): String {
        val f = File(filesDir, "settings.json")
        return if (f.isFile) f.readText() else "{}"
    }

    override fun onDestroy() {
        python.shutdown()
        sidecar.shutdown()
        super.onDestroy()
    }
}
