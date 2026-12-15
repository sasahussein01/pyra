package com.sasahussein.pyra

import org.json.JSONObject

/**
 * Turns the tkinter layer's JSON instructions into Tcl.
 *
 * The Python layer already emits one instruction per widget call. Flutter used
 * to draw them; Tk can draw them just as well, because they say the same things
 * a Tcl script would: make a frame, put a label in it, pack it at the top.
 *
 * Widget paths live in the Tcl array `::pyra`, keyed by the layer's widget id,
 * so a later instruction can find the widget it refers to.
 */
object TclRender {

    fun toTcl(json: String): List<String> {
        val o = try {
            JSONObject(json)
        } catch (t: Throwable) {
            return emptyList()
        }
        val id = o.optInt("id", 0)
        val opts = o.optJSONObject("opts") ?: JSONObject()
        return when (o.optString("op")) {
            "window" -> {
                // The layer's widgets go into Tk's root window, not a toplevel:
                // they are packed against "." and this is the window on screen.
                val title = opts.optString("title", "Pyra")
                val geometry = opts.optString("geometry", "")
                val place = if (geometry.isNotEmpty()) {
                    "wm geometry . ${q(geometry)}"
                } else {
                    "wm geometry . \"[winfo screenwidth .]x[winfo screenheight .]+0+0\""
                }
                listOf(
                    "set ::pyra($id) .",
                    "catch {$place}",
                    "catch {wm title . ${q(title)}}",
                    // Tk draws its own grey decoration frame; we draw the bar.
                    "catch {wm overrideredirect . 1}",
                    "catch {destroy .pyra_hdr}",
                    "catch {frame .pyra_hdr -background \"#000000\" -height 56}",
                    "catch {pack .pyra_hdr -side top -fill x}",
                    "catch {pack propagate .pyra_hdr 0}",
                    "catch {button .pyra_hdr.back -text \"\u2190\" -background \"#000000\" -foreground \"#ffffff\" -activebackground \"#000000\" -activeforeground \"#ffffff\" -relief flat -borderwidth 0 -highlightthickness 0 -font {Helvetica 17} -command {::pyra_fire -1}}",
                    "catch {pack .pyra_hdr.back -side left -padx 6}",
                    "catch {label .pyra_hdr.t -text ${q(title)} -background \"#000000\" -foreground \"#ffffff\" -anchor w -font {Helvetica 15}}",
                    "catch {pack .pyra_hdr.t -side left -fill x -expand 1 -padx 4}",
                )
            }
            "widget" -> listOfNotNull(widget(id, o, opts))
            "geometry" -> geometry(id, o, opts)
            "config" -> config(id, opts)
            "value" -> value(id, o.optString("value", ""))
            "items" -> items(id, o)
            "canvas" -> canvas(id, o)
            "destroy" -> listOf("catch {destroy \$::pyra($id)}")
            "menu" -> emptyList()
            else -> emptyList()
        }
    }

    private fun widget(id: Int, o: JSONObject, opts: JSONObject): String? {
        val kind = o.optString("kind", "")
        val command = when (kind) {
            "Label" -> "label"
            "Button" -> "button"
            "Entry" -> "entry"
            "Text" -> "text"
            "Listbox" -> "listbox"
            "Checkbutton" -> "checkbutton"
            "Radiobutton" -> "radiobutton"
            "Scale" -> "scale"
            "Canvas" -> "canvas"
            "Frame" -> "frame"
            "LabelFrame" -> "labelframe"
            "Menu" -> "menu"
            else -> return null
        }
        val parentId = o.optInt("parent", 0)
        val parent = if (parentId == 0) "." else "\$::pyra($parentId)"
        val parentExists = if (parentId == 0) "1" else "[info exists ::pyra(" + parentId + ")]"
        // Tk wants the full path of the new widget, not just its parent
        val path = "$parent.l$id"
        val parts = StringBuilder("set ::pyra($id) [$command $path")
        opts.optString("text", "").let { if (it.isNotEmpty()) parts.append(" -text ${q(it)}") }
        if (opts.has("width")) parts.append(" -width ${opts.optInt("width")}")
        if (opts.has("height")) parts.append(" -height ${opts.optInt("height")}")
        opts.optString("fg", "").let { if (it.isNotEmpty()) parts.append(" -fg ${q(it)}") }
        opts.optString("bg", "").let { if (it.isNotEmpty()) parts.append(" -bg ${q(it)}") }
        if (opts.has("font")) {
            val spec = font(opts.opt("font"))
            if (spec != null) parts.append(" -font {$spec}")
        }
        if (kind == "Button") parts.append(" -command {::pyra_fire $id}")
        parts.append("]")
        return "if {$parentExists} {" + parts.toString() + "}"
    }

    private fun geometry(id: Int, o: JSONObject, opts: JSONObject): List<String> {
        val manager = o.optString("manager", "pack")
        val w = "\$::pyra($id)"
        val args = StringBuilder()
        if (manager == "pack") {
            opts.optString("side", "").let { if (it.isNotEmpty()) args.append(" -side $it") }
            opts.optString("fill", "").let { if (it.isNotEmpty()) args.append(" -fill $it") }
            if (opts.optBoolean("expand", false)) args.append(" -expand 1")
            if (opts.has("padx")) args.append(" -padx ${opts.optInt("padx")}")
            if (opts.has("pady")) args.append(" -pady ${opts.optInt("pady")}")
            return listOf("catch {pack $w$args}")
        }
        if (manager == "grid") {
            if (opts.has("row")) args.append(" -row ${opts.optInt("row")}")
            if (opts.has("column")) args.append(" -column ${opts.optInt("column")}")
            if (opts.has("padx")) args.append(" -padx ${opts.optInt("padx")}")
            if (opts.has("pady")) args.append(" -pady ${opts.optInt("pady")}")
            opts.optString("sticky", "").let { if (it.isNotEmpty()) args.append(" -sticky $it") }
            return listOf("catch {grid $w$args}")
        }
        if (opts.has("x") || opts.has("y")) {
            args.append(" -x ${opts.optInt("x")} -y ${opts.optInt("y")}")
        }
        return listOf("catch {place $w$args}")
    }

    private fun value(id: Int, value: String): List<String> {
        val w = "\$::pyra($id)"
        return listOf(
            "catch {$w delete 0 end}",
            "catch {$w insert 0 ${q(value)}}",
            "catch {$w configure -text ${q(value)}}",
        )
    }

    /**
     * A later configure() call. The window's title and geometry belong to the
     * header bar we draw; everything else goes to the widget itself.
     */
    private fun config(id: Int, opts: JSONObject): List<String> {
        val out = mutableListOf<String>()
        val isWindow = "[info exists ::pyra($id)] && \$::pyra($id) eq \".\""
        val isWidget = "[info exists ::pyra($id)] && \$::pyra($id) ne \".\""
        opts.optString("title", "").let {
            if (it.isNotEmpty()) {
                out.add("if {$isWindow} {catch {.pyra_hdr.t configure -text ${q(it)}}}")
                out.add("if {$isWindow} {catch {wm title . ${q(it)}}}")
            }
        }
        opts.optString("geometry", "").let {
            if (it.isNotEmpty()) out.add("if {$isWindow} {catch {wm geometry . ${q(it)}}}")
        }
        opts.optString("text", "").let {
            if (it.isNotEmpty()) out.add("if {$isWidget} {catch {\$::pyra($id) configure -text ${q(it)}}}")
        }
        opts.optString("bg", "").let {
            if (it.isNotEmpty()) out.add("if {$isWidget} {catch {\$::pyra($id) configure -background ${q(it)}}}")
        }
        opts.optString("fg", "").let {
            if (it.isNotEmpty()) out.add("if {$isWidget} {catch {\$::pyra($id) configure -foreground ${q(it)}}}")
        }
        return out
    }

    /** A tkinter font, either {"size": 16} or the ("family", 16, "bold") tuple. */
    private fun font(f: Any?): String? {
        var size = 0
        var bold = false
        when (f) {
            is JSONObject -> {
                size = f.optInt("size", 0)
                bold = f.optString("weight", "").equals("bold", true) ||
                    f.optBoolean("bold", false) ||
                    f.optString("slant", "").equals("italic", true)
            }
            is org.json.JSONArray -> {
                for (i in 0 until f.length()) {
                    when (val v = f.opt(i)) {
                        is Number -> size = v.toInt()
                        is String -> if (v.equals("bold", true)) bold = true
                    }
                }
            }
            else -> return null
        }
        if (size <= 0) return null
        return "Helvetica $size${if (bold) " bold" else ""}"
    }

    /** Canvas items: the layer re-sends the whole list, so clear and redraw. */
    private fun canvas(id: Int, o: JSONObject): List<String> {
        val list = o.optJSONArray("items") ?: return emptyList()
        val w = "\$::pyra($id)"
        val guard = "if {[info exists ::pyra($id)]} "
        val out = mutableListOf("${guard}{catch {$w delete all}}")
        for (i in 0 until list.length()) {
            val item = list.optJSONObject(i) ?: continue
            val extra = StringBuilder()
            item.optString("fill", "").let { if (it.isNotEmpty()) extra.append(" -fill ${q(it)}") }
            item.optString("outline", "").let { if (it.isNotEmpty()) extra.append(" -outline ${q(it)}") }
            if (item.has("width")) extra.append(" -width ${item.optInt("width")}")
            val draw = when (item.optString("kind")) {
                "rect" -> "create rectangle ${n(item, "x1")} ${n(item, "y1")} ${n(item, "x2")} ${n(item, "y2")}$extra"
                "oval" -> "create oval ${n(item, "x1")} ${n(item, "y1")} ${n(item, "x2")} ${n(item, "y2")}$extra"
                "line" -> {
                    val coords = item.optJSONArray("coords")
                    if (coords == null) continue
                    val pts = (0 until coords.length()).joinToString(" ") { "${coords.optDouble(it, 0.0)}" }
                    "create line $pts$extra"
                }
                "text" -> {
                    val anchor = item.optString("anchor", "").let { if (it.isEmpty()) "" else " -anchor $it" }
                    "create text ${n(item, "x")} ${n(item, "y")} -text ${q(item.optString("text", ""))}$anchor$extra"
                }
                else -> continue
            }
            out.add("${guard}{catch {$w $draw}}")
        }
        return out
    }

    private fun n(o: JSONObject, key: String): String = o.optDouble(key, 0.0).toString()

    private fun items(id: Int, o: JSONObject): List<String> {
        val w = "\$::pyra($id)"
        val list = o.optJSONArray("items") ?: return emptyList()
        val out = mutableListOf("catch {$w delete 0 end}")
        for (i in 0 until list.length()) {
            out.add("catch {$w insert end ${q(list.optString(i))}}")
        }
        return out
    }

    /** Quote a value for Tcl without letting a script through. */
    private fun q(s: String): String {
        val escaped = StringBuilder()
        for (c in s) {
            when (c) {
                '\\', '[', ']', '$', '"' -> escaped.append('\\').append(c)
                '\n' -> escaped.append("\\n")
                else -> escaped.append(c)
            }
        }
        return "\"$escaped\""
    }
}
