#!/usr/bin/env python3
"""Export a silent 24-second vertical launch slideshow from the six PNG cards."""
from pathlib import Path
import json
import os
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
ffmpeg = os.environ.get("AICADEMY_FFMPEG") or shutil.which("ffmpeg")
if not ffmpeg and Path("/opt/homebrew/bin/ffmpeg").exists():
    ffmpeg = "/opt/homebrew/bin/ffmpeg"
if not ffmpeg:
    raise SystemExit("Install ffmpeg or set AICADEMY_FFMPEG to its executable path.")
campaign = json.loads((root / "source/campaign.json").read_text())
out = root / "assets/video"
out.mkdir(exist_ok=True)
sequence = out / ".frames.ffconcat"
def quoted(path):
    return "'" + str(path).replace("'", "'\\''") + "'"
entries = ["ffconcat version 1.0"]
for card in campaign["cards"]:
    frame = root / "assets/png" / (card["id"] + ".png")
    if not frame.exists():
        raise SystemExit("Render the PNG assets first.")
    entries.extend(["file " + quoted(frame), "duration 4"])
entries.append("file " + quoted(frame))
sequence.write_text("\n".join(entries) + "\n")
try:
    subprocess.run([ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
                    "-safe", "0", "-i", str(sequence), "-vf",
                    "pad=1080:1920:0:285:color=0xFAF7EF,fps=30,format=yuv420p",
                    "-t", "24", "-an", "-c:v", "libx264", "-crf", "19",
                    "-preset", "medium", "-movflags", "+faststart",
                    str(out / "aicademy-v3-launch-24s.mp4")], check=True)
finally:
    sequence.unlink(missing_ok=True)
print(out / "aicademy-v3-launch-24s.mp4")
