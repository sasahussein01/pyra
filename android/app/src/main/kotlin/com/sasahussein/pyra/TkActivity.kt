package com.sasahussein.pyra

import android.os.Bundle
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
        try {
            unpack("tcl8.6", File(files, "tcl8.6"))
            unpack("tk8.6", File(files, "tk8.6"))
            Os.setenv("TCL_LIBRARY", File(files, "tcl8.6").absolutePath, true)
            Os.setenv("TK_LIBRARY", File(files, "tk8.6").absolutePath, true)
            // Tk's font setup expands "~"; Android does not set HOME for apps.
            Os.setenv("HOME", files.absolutePath, true)
            Os.setenv("TMPDIR", files.absolutePath, true)
        } catch (t: Throwable) {
            Log.e("pyra", "could not unpack the Tcl and Tk libraries", t)
        }
        super.onCreate(saved)
        TkHost.current = this
        TkHost.started()
    }

    override fun onDestroy() {
        TkHost.current = null
        TkHost.stopped()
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
        /** Hand one Tcl command to the interpreter that lives on SDL's thread. */
        @JvmStatic
        external fun nativeEval(tcl: String)
    }
}
