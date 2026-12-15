package com.sasahussein.pyra

import android.os.Bundle
import com.chaquo.python.Python
import android.system.Os
import android.util.Log
import org.libsdl.app.SDLActivity
import java.io.File
import java.io.FileOutputStream

/**
 * Real Tk, drawn by Tk.
 *
 * SDL runs `SDL_main` from `libmain.so` on its own thread; that is where Tcl and
 * Tk are initialized and where Tk's event loop runs. This activity only gets the
 * environment ready (the Tcl and Tk script libraries have to be real files) and
 * tells [TkHost] that Tk is alive, so the tkinter layer's instructions come here
 * instead of to Flutter.
 */
class TkActivity : SDLActivity() {
    override fun onCreate(saved: Bundle?) {
        val files = filesDir
        probeActivity = if (intent.getBooleanExtra("nativeProbe", false) || intent.getBooleanExtra("nativeRun", false)) this else null
        try {
            unpack("tcl8.6", File(files, "tcl8.6"))
            unpack("tk8.6", File(files, "tk8.6"))
            if (probeActivity === this) unpack("native-tkinter", File(files, "native-tkinter"))
            Os.setenv("TCL_LIBRARY", File(files, "tcl8.6").absolutePath, true)
            Os.setenv("TK_LIBRARY", File(files, "tk8.6").absolutePath, true)
            // Tk's font setup expands "~"; Android does not set HOME for apps.
            Os.setenv("HOME", files.absolutePath, true)
            Os.setenv("TMPDIR", files.absolutePath, true)
        } catch (t: Throwable) {
            Log.e("pyra", "could not unpack the Tcl and Tk libraries", t)
        }
        super.onCreate(saved)
        if (probeActivity !== this) {
            TkHost.current = this
            TkHost.started()
        }
    }

    /** Tk draws inside SDL's surface; report where that surface is. */
    override fun onResume() {
        super.onResume()
        // The surface view exists a moment after the window; look again then.
        window?.decorView?.postDelayed({ reportSurface(0) }, 600)
    }

    private fun reportSurface(attempt: Int) {
        try {
            val surface = findSurface(window?.decorView) ?: return
            val location = IntArray(2)
            surface.getLocationOnScreen(location)
            PyraBridge.tkSurfaceLeft = location[0]
            PyraBridge.tkSurfaceTop = location[1]
            Log.i("pyra", "Tk surface at ${location[0]},${location[1]}")
        } catch (t: Throwable) {
            if (attempt >= 5) {
                Log.w("pyra", "could not read the Tk surface position", t)
            } else {
                window?.decorView?.postDelayed({ reportSurface(attempt + 1) }, 400)
            }
        }
    }

    private fun findSurface(view: android.view.View?): android.view.View? {
        if (view == null) return null
        if (view is android.view.SurfaceView) return view
        if (view is android.view.ViewGroup) {
            for (index in 0 until view.childCount) {
                val found = findSurface(view.getChildAt(index))
                if (found != null) return found
            }
        }
        return null
    }

    override fun onDestroy() {
        if (probeActivity === this) {
            probeActivity = null
        } else {
            TkHost.current = null
            TkHost.stopped()
        }
        super.onDestroy()
    }

    private fun unpack(assetPath: String, target: File) {
        val children = assets.list(assetPath) ?: return
        if (children.isEmpty()) {
            copyFile(assetPath, target)
            return
        }
        if (!target.isDirectory && !target.mkdirs()) {
            throw java.io.IOException("cannot create $target")
        }
        for (child in children) {
            unpack("$assetPath/$child", File(target, child))
        }
    }

    private fun copyFile(assetPath: String, target: File) {
        target.parentFile?.let { if (!it.isDirectory && !it.mkdirs()) throw java.io.IOException("cannot create $it") }
        assets.open(assetPath).use { input ->
            FileOutputStream(target).use { output ->
                val buffer = ByteArray(8192)
                while (true) {
                    val n = input.read(buffer)
                    if (n <= 0) break
                    output.write(buffer, 0, n)
                }
            }
        }
    }

    companion object {
        data class NativeRun(val id: String, val code: String, val file: String)
        @Volatile var pendingRun: NativeRun? = null
        @Volatile var renderer: String = "App"
        @Volatile private var probeActivity: TkActivity? = null

        @JvmStatic
        fun runNativeProbe(): Boolean {
            val activity = probeActivity ?: return false
            val request = pendingRun
            pendingRun = null
            try {
                val runtime = Python.getInstance().getModule("pyra.runtime")
                if (request == null) {
                    runtime.callAttr("native_window_probe", activity.filesDir.absolutePath,
                        activity.applicationInfo.nativeLibraryDir)
                } else {
                    renderer = "Native tkinter"
                    val ran = runtime.callAttr("run_native_script", request.id, request.code, request.file,
                        activity.filesDir.absolutePath).toBoolean()
                    if (!ran) {
                        renderer = "App fallback"
                        runtime.callAttr("run", request.id, request.code, request.file)
                    }
                }
            } catch (e: Throwable) {
                Log.e("pyra-native-tk", "Native window run failed", e)
                if (request != null) PyraBridge.event(request.id, "exit", "{\"status\":1,\"elapsed\":0}")
            }
            return true
        }

        /** Hand one Tcl command to the interpreter that lives on SDL's thread. */
        @JvmStatic
        external fun nativeEval(tcl: String)
    }
}
