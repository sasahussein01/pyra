package com.sasahussein.pyra

import android.content.Context
import android.content.Intent
import com.chaquo.python.Python
import java.util.concurrent.LinkedBlockingQueue

/**
 * Where the tkinter layer's render instructions go.
 *
 * The Python `tkinter` layer emits one JSON instruction per widget call. Until
 * now those went to Flutter, which drew a look-alike. When the Tk renderer is
 * on they go to the Tk activity instead, and Tk itself draws them.
 *
 * The Python side is untouched either way: it still emits the same JSON, and
 * events still arrive through `tkinter.tk_event`.
 */
object TkHost {
    /** The Tk activity is up and drawing, so instructions go there. */
    @Volatile
    var active: Boolean = false
        private set

    /** The user asked for the Tk renderer in settings. */
    @Volatile
    var wanted: Boolean = false

    private val queue = LinkedBlockingQueue<String>()

    /** Instructions waiting for Tk to evaluate them. */
    fun push(json: String) {
        queue.offer(json)
    }

    fun take(): String? = queue.poll()

    /**
     * True once the activity exists and has taken over. A single consumer
     * thread turns the queued JSON into Tcl and hands it to the interpreter,
     * which lives on SDL's thread and evaluates it there.
     */
    fun started() {
        active = true
        Thread {
            while (active) {
                val json = try {
                    queue.poll(1, java.util.concurrent.TimeUnit.SECONDS)
                } catch (t: InterruptedException) {
                    null
                } ?: continue
                for (command in TclRender.toTcl(json)) {
                    try {
                        TkActivity.nativeEval(command)
                    } catch (t: Throwable) {
                        // The interpreter is gone; the activity is shutting down.
                    }
                }
            }
        }.start()
    }

    fun stopped() {
        active = false
        queue.clear()
    }

    /**
     * A widget in Tk fired something. Hand it to Python through the same door
     * Flutter uses, so a callback written for the app renderer just works.
     */
    @JvmStatic
    fun event(id: Int) {
        try {
            Python.getInstance().getModule("tkinter")
                .callAttr("tk_event", "{\"id\":$id}")
        } catch (t: Throwable) {
            // The Python side may not be up yet; a lost click is not fatal.
        }
    }

    fun start(context: Context) {
        if (active) return
        val intent = Intent(context, TkActivity::class.java)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    }
}
