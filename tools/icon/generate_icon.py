#!/usr/bin/env python3
"""Generates the Piano Learner app icon.

Writes the SVG sources to godot/assets/icon/ and lets Godot render the PNGs
the Android export uses (see launcher_icons/* in godot/export_presets.cfg):

    icon.svg / icon_192.png          square icon (project icon, legacy launchers)
    icon_background(_432).svg/png    adaptive icon: dark blue + keyboard
    icon_foreground(_432).svg/png    adaptive icon: glowing notes
    icon_monochrome(_432).svg/png    adaptive icon: themed icons (Android 13+)

Usage (from anywhere):  python3 tools/icon/generate_icon.py
Needs `godot` on the PATH for the PNGs; pass --svg-only to skip them.

Adaptive icons are 432x432, but launchers only show roughly the middle
288x288 and some crop it to a circle of radius 132 around the centre:
keep everything important inside that circle.
"""
import os
import subprocess
import sys

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GODOT_PROJECT = os.path.join(REPO, "godot")
OUT = os.path.join(GODOT_PROJECT, "assets", "icon")
RENDER_SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "render_icons.gd")

# --- layout (all in 432x432 adaptive-icon pixels) ---
KB_TOP = 240          # top edge of the keyboard
KB_WHITE_KEYS = 10    # white keys across the (slightly wider than the icon) keyboard
KB_BLACK_H = 60       # black key length
NOTE_SCALE = 0.58     # size of the notes (1.0 = the original note art)
NOTE_Y = 168          # vertical centre of the notes
GLOW_RADIUS = 96
MONO_NOTE_SCALE = 0.7
SQUARE_ZOOM = 1.4     # the square icon shows the part of the picture launchers show

DEFS = '''<radialGradient id="bg" cx="50%" cy="40%" r="75%"><stop offset="0" stop-color="#26335a"/><stop offset="1" stop-color="#141b33"/></radialGradient>
<clipPath id="c"><rect x="8" y="8" width="416" height="416" rx="92"/></clipPath>
<radialGradient id="glow" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="#ffb347" stop-opacity="0.6"/><stop offset="0.45" stop-color="#ff9a1f" stop-opacity="0.22"/><stop offset="1" stop-color="#ff9a1f" stop-opacity="0"/></radialGradient>
<linearGradient id="noteFill" gradientUnits="userSpaceOnUse" x1="200" y1="115" x2="250" y2="282"><stop offset="0" stop-color="#ffd27a"/><stop offset="0.45" stop-color="#f29a1c"/><stop offset="1" stop-color="#d0670a"/></linearGradient>
<linearGradient id="white" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffffff"/><stop offset="0.85" stop-color="#eef1f6"/><stop offset="1" stop-color="#c9d0dc"/></linearGradient>
<linearGradient id="black" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2a2d36"/><stop offset="0.8" stop-color="#0e0f14"/><stop offset="1" stop-color="#3a3e4a"/></linearGradient>'''

# two beamed eighth notes, centred around (221, 198)
NOTE_SHAPES = '''<ellipse cx="180" cy="260" rx="27" ry="19" transform="rotate(-22 180 260)"/>
<ellipse cx="262" cy="237" rx="27" ry="19" transform="rotate(-22 262 237)"/>
<rect x="198" y="148" width="9" height="110" rx="3"/><rect x="280" y="125" width="9" height="110" rx="3"/>
<path d="M198 140 L289 117 L289 145 L198 168 Z"/>'''
# glossy highlights on the note heads and the beam
NOTE_SHINE = '''<g fill="#fff"><ellipse cx="172" cy="252" rx="10" ry="5" transform="rotate(-22 172 252)" opacity="0.55"/>
<ellipse cx="254" cy="229" rx="10" ry="5" transform="rotate(-22 254 229)" opacity="0.55"/>
<path d="M201 143 L286 121.5 L286 125.5 L201 147 Z" opacity="0.45"/></g>'''

# white key index within an octave (C D E F G A B) that has a black key to its right
BLACK_AFTER = {0, 1, 3, 4, 5}


def svg(body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="432" height="432" viewBox="0 0 432 432"><defs>{DEFS}</defs>{body}</svg>\n'


def notes(cx, cy, scale, fill=None):
    art = f'<g fill="{fill}">{NOTE_SHAPES}</g>' if fill else f'<g fill="url(#noteFill)">{NOTE_SHAPES}</g>{NOTE_SHINE}'
    return f'<g transform="translate({cx} {cy}) scale({scale}) translate(-221 -198)">{art}</g>'


def keyboard(x, y, w, h, n, black_h, gap=4, r=7):
    key_w = w / n
    out = [f'<rect x="{x + i * key_w + gap / 2:.1f}" y="{y}" width="{key_w - gap:.1f}" height="{h}" rx="{r}" fill="url(#white)"/>'
           for i in range(n)]
    black_w = key_w * 0.58
    for i in range(n - 1):
        if i % 7 in BLACK_AFTER:
            out.append(f'<rect x="{x + (i + 1) * key_w - black_w / 2:.1f}" y="{y - 1}" width="{black_w:.1f}" '
                       f'height="{black_h}" rx="{r * 0.6:.1f}" fill="url(#black)"/>')
    return "".join(out)


def build():
    background = ('<rect width="432" height="432" fill="url(#bg)"/>'
                  f'<rect x="-200" y="{KB_TOP - 4}" width="832" height="400" fill="#0b1022"/>'
                  + keyboard(-24, KB_TOP, 480, 440 - KB_TOP, KB_WHITE_KEYS, KB_BLACK_H))
    foreground = (f'<circle cx="216" cy="{NOTE_Y - 4}" r="{GLOW_RADIUS}" fill="url(#glow)"/>'
                  + notes(216, NOTE_Y, NOTE_SCALE))
    square = (f'<g clip-path="url(#c)"><g transform="translate(216 216) scale({SQUARE_ZOOM}) translate(-216 -216)">'
              + background + foreground + '</g></g>'
              '<rect x="8" y="8" width="416" height="416" rx="92" fill="none" stroke="#5bc0de" stroke-width="6" opacity="0.6"/>')
    return {
        "icon.svg": svg(square),
        "icon_background.svg": svg(background),
        "icon_foreground.svg": svg(foreground),
        "icon_monochrome.svg": svg(notes(216, 200, MONO_NOTE_SCALE, fill="#ffffff")),
    }


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, content in build().items():
        with open(os.path.join(OUT, name), "w") as f:
            f.write(content)
        print("wrote", os.path.relpath(os.path.join(OUT, name), REPO))
    if "--svg-only" in sys.argv:
        return
    subprocess.run(["godot", "--headless", "--path", GODOT_PROJECT, "--script", RENDER_SCRIPT], check=True)


if __name__ == "__main__":
    main()
