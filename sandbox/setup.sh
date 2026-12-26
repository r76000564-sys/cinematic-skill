#!/usr/bin/env bash
# Install everything cinematic-film needs, on a machine where apt/brew cannot reach the network
# (only npm + PyPI + github.com are reachable). Safe to run again: every step checks first.
#
#   bash sandbox/setup.sh            # ffmpeg, python deps, fonts, scratch voice, GL shims
#   bash sandbox/setup.sh --check    # only report what is already there
#
# On a normal laptop you do not need this: `pip install -r requirements.txt`, `apt install ffmpeg
# espeak-ng` and you are done.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$HERE")"
CHECK_ONLY=0
[ "${1:-}" = "--check" ] && CHECK_ONLY=1

SUDO=""
if [ "$(id -u)" -ne 0 ] && sudo -n true 2>/dev/null; then SUDO="sudo "; fi
say() { printf '\n== %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

say "cinematic-film sandbox setup  (root: $ROOT)"
echo "sudo: ${SUDO:-none}   python: $(python3 -V 2>&1)"

if [ "$CHECK_ONLY" = 1 ]; then
  python3 "$ROOT/skills/cinematic-film/scripts/check_setup.py"
  exit 0
fi

# ---------------------------------------------------------------- 1. ffmpeg + ffprobe -------------
# npm tarballs carry the binaries themselves; github release assets are not reachable here.
if have ffmpeg && have ffprobe; then
  say "ffmpeg already on PATH: $(ffmpeg -version | head -1)"
else
  say "installing ffmpeg + ffprobe from npm (@ffmpeg-installer / @ffprobe-installer)"
  mkdir -p "$TMP/ff" && ( cd "$TMP/ff" && npm init -y >/dev/null 2>&1 \
    && npm install --no-audit --no-fund @ffmpeg-installer/ffmpeg @ffprobe-installer/ffprobe >/dev/null 2>&1 )
  ${SUDO}install -m 755 "$TMP/ff/node_modules/@ffmpeg-installer/linux-x64/ffmpeg" /usr/local/bin/ffmpeg
  ${SUDO}install -m 755 "$TMP/ff/node_modules/@ffprobe-installer/linux-x64/ffprobe" /usr/local/bin/ffprobe
  have ffmpeg && echo "ffmpeg: $(ffmpeg -version | head -1)"
fi

# ---------------------------------------------------------------- 2. python packages --------------
say "python packages (skia-python, numpy, pillow, scipy)"
# Debian/Ubuntu mark the system python as externally managed; --user keeps it out of the distro path.
pip3 install -q --user --break-system-packages -r "$ROOT/requirements.txt" \
  imageio-ffmpeg espeakng-loader 2>&1 | tail -3 \
  || pip3 install -q -r "$ROOT/requirements.txt" imageio-ffmpeg espeakng-loader 2>&1 | tail -3

# a newer ffmpeg than the npm build, straight out of the imageio-ffmpeg wheel (9.x, has subtitles)
FFW="$(python3 -c 'import imageio_ffmpeg as f; print(f.get_ffmpeg_exe())' 2>/dev/null)"
if [ -n "$FFW" ]; then
  CUR="$(ffmpeg -version 2>/dev/null | head -1 | awk '{print $3}')"
  NEW="$("$FFW" -version 2>/dev/null | head -1 | awk '{print $3}')"
  if [ "$CUR" != "$NEW" ]; then
    say "upgrading ffmpeg $CUR -> $NEW (from the imageio-ffmpeg wheel)"
    ${SUDO}install -m 755 "$FFW" /usr/local/bin/ffmpeg
  fi
fi

# ---------------------------------------------------------------- 3. GL shims ----------------------
# skia-python links libEGL.so.1 and libGL.so.1 but only draws on the CPU here. Without the libs the
# import fails outright, so satisfy the linker with stubs when the real ones are absent.
# NB: find the .so by globbing site-packages, not by importing skia — the import is exactly what fails
# when libEGL is missing, so an import-based probe would skip the fix it is meant to trigger.
SO="$(python3 - <<'PY' 2>/dev/null
import glob, site, sys
seen = []
for d in site.getsitepackages() + [site.getusersitepackages()]:
    seen += glob.glob(d + "/skia*.so") + glob.glob(d + "/skia*.pyd")
print(seen[0] if seen else "")
PY
)"
[ -z "${SO:-}" ] && SO="$(ls "$(python3 -c 'import site;print(site.getusersitepackages())')"/skia*.so 2>/dev/null | head -1)"
if [ -n "${SO:-}" ] && ldd "$SO" 2>/dev/null | grep -q "libEGL.so.1 => not found"; then
  say "skia cannot find libEGL/libGL: building stub libraries"
  mkdir -p "$TMP/gl" && cd "$TMP/gl"
  SYMS="$(objdump -T "$SO" | awk '$3=="*UND*" || $4=="*UND*" {print $NF}' | grep -iE '^(egl|gl)' | sort -u)"
  { echo '#include <stddef.h>'; while read -r s; do echo "void $s(void) {}"; done <<< "$SYMS"; } > stub.c
  for lib in libGL.so.1 libEGL.so.1; do
    gcc -shared -fPIC -o "$lib" stub.c -Wl,-soname,"$lib"
    ${SUDO}install -m 755 "$lib" "/usr/local/lib/$lib"
  done
  ${SUDO}/sbin/ldconfig 2>/dev/null || true
  cd - >/dev/null
fi
python3 -c "import skia; print('skia', skia.__version__)" 2>&1 | tail -1

# ---------------------------------------------------------------- 4. fonts --------------------------
# get_fonts.py pulls raw.githubusercontent.com, which is blocked here; a sparse clone of the same
# Google Fonts repo over github.com gives the identical files.
say "fonts: Bebas Neue (cond) and Homemade Apple (hand)"
if fc-list 2>/dev/null | grep -qi "bebas neue"; then
  echo "already installed"
else
  git clone -q --filter=blob:none --sparse --depth 1 https://github.com/google/fonts "$TMP/gfonts" 2>/dev/null \
    && ( cd "$TMP/gfonts" && git sparse-checkout set ofl/bebasneue apache/homemadeapple >/dev/null 2>&1 )
  ${SUDO}mkdir -p /usr/local/share/fonts
  ${SUDO}install -m 644 "$TMP/gfonts/ofl/bebasneue/BebasNeue-Regular.ttf" /usr/local/share/fonts/ 2>/dev/null
  ${SUDO}install -m 644 "$TMP/gfonts/apache/homemadeapple/HomemadeApple-Regular.ttf" /usr/local/share/fonts/ 2>/dev/null
  ${SUDO}fc-cache -f >/dev/null 2>&1 || true
fi

# ---------------------------------------------------------------- 5. scratch voice -----------------
say "scratch voice: espeak-ng"
if have espeak-ng; then
  echo "already on PATH"
else
  # the espeakng-loader wheel ships libespeak-ng + data; sandbox/espeak-ng drives it like the CLI
  ${SUDO}install -m 755 "$HERE/espeak-ng" /usr/local/bin/espeak-ng
fi
espeak-ng -m -s 165 -w "$TMP/voice_test.wav" "<speak>Scratch voice ready.</speak>" 2>/dev/null \
  && echo "espeak-ng speaks: $(ffprobe -v error -show_entries format=duration -of csv=p=0 "$TMP/voice_test.wav")s"

# ---------------------------------------------------------------- 6. editing extras ----------------
# Editing a finished film: cut, trim, transitions, subtitles. All PyPI, so they work here.
# auto-editor is skipped on purpose: it downloads its binary from GitHub releases, which is blocked.
say "editing extras: moviepy, ffmpeg-python, pysubs2"
pip3 install -q --user --break-system-packages moviepy ffmpeg-python pysubs2 2>&1 | tail -2 \
  || pip3 install -q moviepy ffmpeg-python pysubs2 2>&1 | tail -2
python3 -c "import moviepy, ffmpeg, pysubs2; print('moviepy', moviepy.__version__, '| pysubs2', pysubs2.__version__)" 2>&1 | tail -1

# ---------------------------------------------------------------- 7. report ------------------------
say "check_setup"
python3 "$ROOT/skills/cinematic-film/scripts/check_setup.py"
