package com.sasahussein.tkprobe;

import android.os.Bundle;
import android.system.Os;
import android.util.Log;

import org.libsdl.app.SDLActivity;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;

/**
 * Hosts SDL, and through SDL, real Tk.
 *
 * SDL runs SDL_main from libmain.so on its own thread. Before that happens this
 * activity unpacks the Tcl and Tk script libraries out of assets into the app's
 * files directory and points TCL_LIBRARY and TK_LIBRARY at them, because Tcl
 * and Tk read their library scripts from a real filesystem path.
 *
 * Tk itself was compiled with TK_LIBRARY pointing at
 * /data/data/com.sasahussein.tkprobe/files/tk8.6, which is where the unpack
 * below puts it.
 */
public class TkActivity extends SDLActivity {
    private static final String TAG = "tkprobe";

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        File files = getFilesDir();
        try {
            File tcl = new File(files, "tcl8.6");
            File tk = new File(files, "tk8.6");
            unpack("tcl8.6", tcl);
            unpack("tk8.6", tk);
            Os.setenv("TCL_LIBRARY", tcl.getAbsolutePath(), true);
            Os.setenv("TK_LIBRARY", tk.getAbsolutePath(), true);
            // Tk's font setup expands "~", which needs HOME; Android does not
            // set it for apps.
            Os.setenv("HOME", files.getAbsolutePath(), true);
            Os.setenv("TMPDIR", files.getAbsolutePath(), true);
            Log.i(TAG, "libraries at " + tcl.getAbsolutePath() + " and " + tk.getAbsolutePath());
        } catch (Exception e) {
            Log.e(TAG, "unpacking the Tcl and Tk libraries failed", e);
        }
        super.onCreate(savedInstanceState);
    }

    /** Copy an asset directory tree into a real directory. */
    private void unpack(String assetPath, File target) throws IOException {
        String[] children = getAssets().list(assetPath);
        if (children == null) {
            return;
        }
        if (children.length == 0) {
            copyFile(assetPath, target);
            return;
        }
        if (!target.isDirectory() && !target.mkdirs()) {
            throw new IOException("cannot create " + target);
        }
        for (String child : children) {
            unpack(assetPath + "/" + child, new File(target, child));
        }
    }

    private void copyFile(String assetPath, File target) throws IOException {
        File parent = target.getParentFile();
        if (parent != null && !parent.isDirectory() && !parent.mkdirs()) {
            throw new IOException("cannot create " + parent);
        }
        try (InputStream in = getAssets().open(assetPath);
             OutputStream out = new FileOutputStream(target)) {
            byte[] buffer = new byte[8192];
            int n;
            while ((n = in.read(buffer)) > 0) {
                out.write(buffer, 0, n);
            }
        }
    }
}
