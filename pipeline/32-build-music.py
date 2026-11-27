#!/usr/bin/env python3
"""
32 - The cleared music library for the clip studio.

    python3 pipeline/32-build-music.py [MUSIC folder]

Reads the HCA MUSIC folder in Dropbox (MCS PROJECTS 2026/HCA HEALTHCARE/WHY
HCA 2026/MUSIC). Only the numbered folders count: each holds the Epidemic
Sound track Made Clear used on that HCA film ("05 The Harborne", "12 Pillar 2
- Research & Innovation"...). Stems, zips and the Downloads folder (licensed
but never used on an HCA film) are left out, so the studio offers exactly the
tracks already used in HCA work and nothing else.

Writes:
  site/music/tracks.json     id, title, artist, the film it was used on,
                             duration, and the master file's path inside MUSIC
  site/music/<id>.m4a        a 128 kbps listening copy for the studio. The
                             renderer always mixes from the master.
"""
import json
import pathlib
import re
import subprocess
import sys

REPO = pathlib.Path(__file__).resolve().parent.parent
DEFAULT = pathlib.Path("/Users/mikeclear/Made Clear Studios Dropbox/MCS PROJECTS 2026/HCA HEALTHCARE/WHY HCA 2026/MUSIC")
EXTS = {".wav": 0, ".aif": 0, ".aiff": 0, ".mp3": 1, ".m4a": 1}   # prefer lossless


def slug(s):
    return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")


def duration(p):
    return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                                 "-of", "csv=p=0", str(p)], capture_output=True, text=True, check=True).stdout)


def main():
    src = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT
    out = REPO / "site" / "music"
    out.mkdir(parents=True, exist_ok=True)
    tracks = {}
    for folder in sorted(d for d in src.iterdir() if d.is_dir() and re.match(r"^\d+\s", d.name)):
        used_in = re.sub(r"^\d+\s+", "", folder.name)
        for f in folder.rglob("*"):
            if f.suffix.lower() not in EXTS or "STEMS" in f.name or f.name.startswith("."):
                continue
            m = re.match(r"^ES_(.+?) - (.+)$", f.stem)
            title, artist = (m.group(1), m.group(2)) if m else (f.stem, "")
            tid = slug(f"{title} {artist}")
            rank = EXTS[f.suffix.lower()]
            if tid in tracks and tracks[tid]["_rank"] <= rank:
                if used_in not in tracks[tid]["usedIn"]:
                    tracks[tid]["usedIn"].append(used_in)
                continue
            prev = tracks.get(tid, {}).get("usedIn", [])
            tracks[tid] = {"id": tid, "title": title, "artist": artist, "source": "Epidemic Sound",
                           "usedIn": sorted(set(prev + [used_in])), "file": str(f.relative_to(src)),
                           "duration": round(duration(f), 2), "_rank": rank}
    for t in tracks.values():
        t.pop("_rank")
        m4a = out / f"{t['id']}.m4a"
        if not m4a.exists():
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(src / t["file"]), "-vn",
                            "-c:a", "aac", "-b:a", "128k", str(m4a)], check=True)
        t["preview"] = f"music/{t['id']}.m4a"
    lib = {"note": "Cleared for HCA: only Epidemic Sound tracks Made Clear has used on HCA films.",
           "tracks": sorted(tracks.values(), key=lambda t: t["usedIn"][0])}
    (out / "tracks.json").write_text(json.dumps(lib, indent=1))
    for t in lib["tracks"]:
        print(f"{t['title']} - {t['artist']} ({t['duration']:.0f}s) used in {', '.join(t['usedIn'])}")


if __name__ == "__main__":
    main()
