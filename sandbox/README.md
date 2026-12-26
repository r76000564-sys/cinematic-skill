# Sandbox / offline install (Hinglish)

Ye folder us machine ke liye hai jahan `apt` ya `brew` internet tak nahi pahunchte — yahan sirf
`github.com`, `registry.npmjs.org` aur `pypi.org` khulte hain. Ek command me poora setup:

```bash
bash sandbox/setup.sh          # install / repair everything
bash sandbox/setup.sh --check  # sirf report: kya-kya already installed hai
```

Normal laptop par iski zaroorat nahi: `pip install -r requirements.txt`,
`apt install ffmpeg espeak-ng` (ya `brew install ffmpeg espeak-ng`) kaafi hai.

## Is machine par kya install hua

| Cheez | Kaise | Note |
| --- | --- | --- |
| `ffmpeg` 9.0.2 | npm `@ffmpeg-installer` + PyPI `imageio-ffmpeg` wheel | libx264, loudnorm, sidechaincompress, subtitles — sab hai |
| `ffprobe` | npm `@ffprobe-installer` | duration/stream info ke liye |
| `skia-python` 144.1, `numpy`, `pillow`, `scipy` | `pip install -r requirements.txt` | film engine inhi par chalta hai |
| `libEGL.so.1`, `libGL.so.1` | stub shared libs (skia inhe link karta hai, CPU par draw karta hai) | inke bina `import skia` hi fail hota tha |
| Bebas Neue, Homemade Apple | `google/fonts` ka sparse clone | `cond` aur `hand` text roles ke liye |
| `espeak-ng` | `sandbox/espeak-ng` shim + PyPI `espeakng-loader` | free scratch voice, film ki timing isi se banti hai |

Verify: `python3 skills/cinematic-film/scripts/check_setup.py` → sab `[ok]`, last line `ready`.

## Editing ke liye (film ban jaane ke baad)

| Tool | Kaam |
| --- | --- |
| `ffmpeg` / `ffprobe` | cut, trim, concat, `xfade` transitions, loudnorm, subtitles burn |
| `moviepy` 2.1.2 | Python se edit: subclip, concatenate, effects, title cards |
| `ffmpeg-python` | ffmpeg ko readable Python graph me likhna |
| `pysubs2` | SRT/ASS subtitles parse, shift, re-time |

```python
from moviepy import VideoFileClip, concatenate_videoclips, vfx
with VideoFileClip("out/final_captions.mp4") as c:
    a = c.subclipped(0, 5).with_effects([vfx.MultiplyColor(0.7)])
    b = c.subclipped(18, 24.8)
    concatenate_videoclips([a, b]).write_videofile("out/cut.mp4", logger=None)
```

`auto-editor` (silence auto-cut) yahan nahi chalta: wo apna binary GitHub releases se laata hai, jo
blocked hai — isliye `pip install auto-editor` ke baad woh download par atak jaata hai.

## Is sandbox me kya band hai

- **Wikimedia Commons** (Commons API aur upload host) — matlab `fetch_commons.py` yahan archive
  photos download nahi kar sakta. Alternatives: apni photos `assets/photos/` me daalo, ya agent se
  image search / AI stills banwa kar `photos.json` me add karao. Licence note `credits.md` me likhna
  mat bhoolo.
- **raw.githubusercontent.com** — isliye `get_fonts.py` ki jagah `setup.sh` ne github.com se clone kiya.
- **GitHub release assets** (`objects.githubusercontent.com`) — koi bhi tool jo apna binary release se
  download karta hai, yahan nahi chalega; npm/PyPI package hi use karo.

## Ek film banane ke steps (starter template)

```bash
cd skills/cinematic-film/scripts
python3 new_project.py ~/my-film --title "My Film"   # ya --example (Wright Brothers, needs Commons)
python3 tts_say.py       --project ~/my-film         # scratch voice, espeak-ng
python3 split_takes.py   --project ~/my-film         # takes ko lines me kaatta hai
python3 build_narration.py --project ~/my-film       # narration.m4a + timing.json
python3 prep_assets.py   --project ~/my-film         # textures/paper/cork grade (ek baar)
python3 render.py        --project ~/my-film --size 1280x720 --out out/draft.mp4 --audio audio/narration.m4a
python3 render.py        --project ~/my-film --cues
python3 build_sfx.py     --project ~/my-film         # sound effects
python3 mix_soundtrack.py --project ~/my-film        # voice + sfx (option --music score.mp3)
python3 burn_captions.py --project ~/my-film --video out/draft.mp4 --audio audio/mix.m4a \
                         --style clean --out out/final_captions.mp4
```

Is machine par speed (2 vCPU, 4 GB RAM, 1 worker): 720p par ~4.6 frames/s — 25 second ki film
~3 minute me render hui, captions ka second pass ~40 second. 1080p par lagbhag 2.2x time.

`prep_assets.py` bhool gaye to render `studio.png not found ... run prep_assets.py` bol kar rukta hai.

## Har naye session me

Sandbox ka `/usr/local`, pip site-packages aur fonts session ke saath reset ho sakte hain, repo files
nahi. Isliye kaam shuru karne se pehle ek baar:

```bash
bash sandbox/setup.sh --check   # agar kuch MISSING bole to: bash sandbox/setup.sh
```
