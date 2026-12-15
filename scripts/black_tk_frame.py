"""Patch AndroWish's window decoration, not the script's Tk widget tree."""
import sys
from pathlib import Path

p = Path(sys.argv[1])
s = p.read_text()
if 'Pyra window chrome' in s:
    raise SystemExit
old = '    *x = _w->atts.width - (fw + buttonSize) * button;'
assert old in s
s = s.replace(old, '''    /* Pyra window chrome: the close action is a left back affordance. */
    *x = (button == DEC_BUTTON_CLOSE) ? fw + buttonSize / 5
                                     : _w->atts.width - (fw + buttonSize) * (button - 1);''', 1)
a = s.index('void\nSdlTkDecDrawFrame(')
section = s[a:]
section = section.replace('0xd9, 0xd9, 0xd9', '0x00, 0x00, 0x00', 1).replace('0x92, 0x92, 0x92', '0x00, 0x00, 0x00', 1).replace('0x82, 0x82, 0x82', '0x00, 0x00, 0x00', 1)
section = section.replace('fakeGC.foreground = SdlTkX.screen->black_pixel;', 'fakeGC.foreground = lightGC->foreground;', 1)
section = section.replace('x = SdlTkX.dec_frame_width * 2;', 'x = bb[0] + bb[2] + SdlTkX.dec_frame_width;', 1)
section = section.replace('if (x > bb[0] - 2 * SdlTkX.dec_frame_width)', 'if (x > w - 2 * SdlTkX.dec_frame_width)', 1)
a0 = section.index('    /* Close box */')
a1 = section.index('#ifdef MIN_MAX_BOXES', a0)
section = section[:a0] + '''    /* Back arrow, retaining Tk's own WM_DELETE_WINDOW handling. */
    {
        XPoint points[3];
        int cx, cy, size;
        GetButtonBounds(_w, DEC_BUTTON_CLOSE, &buttonX, &buttonY,
                        &buttonW, &buttonH);
        cx = buttonX + buttonW / 2;
        cy = buttonY + buttonH / 2;
        size = buttonW / 4;
        if (_w->dec->button == DEC_BUTTON_CLOSE && _w->dec->pressed) {
            savePixel = bgGC->foreground;
            bgGC->foreground = SDL_MapRGB(SdlTkX.sdlsurf->format, 32, 32, 32);
            SdlTkGfxFillRect(d, bgGC, buttonX, buttonY, buttonW, buttonH);
            bgGC->foreground = savePixel;
        }
        lightGC->line_width = SdlTkX.dec_line_width;
        points[0].x = cx + size;
        points[0].y = cy;
        points[1].x = cx - size;
        points[1].y = cy;
        SdlTkGfxDrawLines(d, lightGC, points, 2, CoordModeOrigin);
        points[0].x = cx;
        points[0].y = cy - size;
        points[1].x = cx - size;
        points[1].y = cy;
        points[2].x = cx;
        points[2].y = cy + size;
        SdlTkGfxDrawLines(d, lightGC, points, 3, CoordModeOrigin);
        lightGC->line_width = 1;
    }

''' + section[a1:]
# Avoid a beveled white border beneath and beside the black title bar.
a0 = section.index('    /* inner highlight */')
a1 = section.index('\n}\n', a0)
section = section[:a0] + section[a1:]
a = s.index('void\nSdlTkDecDrawFrame(')
p.write_text(s[:a] + section)
