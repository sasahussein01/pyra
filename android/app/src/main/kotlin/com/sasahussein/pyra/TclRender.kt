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
                val geometry = opts.optString("geometry", "")
                val place = if (geometry.isNotEmpty()) {
                    "wm geometry \$::pyra($id) ${q(geometry)}"
                } else {
                    "wm geometry \$::pyra($id) \"[winfo screenwidth .]x[winfo screenheight .]+0+0\""
                }
                listOf(
                    "catch {toplevel .w$id}",
                    "set ::pyra($id) .w$id",
                    "wm title \$::pyra($id) ${q(opts.optString("title", "Pyra"))}",
                    place,
                )
            }
            "widget" -> listOfNotNull(widget(id, o, opts))
            "geometry" -> geometry(id, o, opts)
            "value" -> value(id, o.optString("value", ""))
            "items" -> items(id, o)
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
            val f = opts.opt("font")
            val size = if (f is JSONObject) f.optInt("size", 0) else 0
            if (size > 0) parts.append(" -font {Helvetica ${size * 2}}")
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
