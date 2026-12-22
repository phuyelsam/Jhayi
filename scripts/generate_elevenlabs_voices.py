#!/usr/bin/env python3
"""
Jhayi — Manifest-Driven Dual-Teacher Studio Voice Pack Generator
------------------------------------------------------------------
Reads `Jhayi/Resources/content_manifest.json` as the SINGLE source of truth for
all spoken guidance cues, synthesizes missing or modified cues (checked via SHA-256),
sets one plain volume per clip (-22.5 LUFS, no limiter), transcodes to AAC `.m4a`,
and writes exact measured durations back to `content_manifest.json`.

COMMERCIAL LICENSING NOTICE:
  ElevenLabs' Free plan does NOT include a commercial license and requires attribution.
  Before shipping Jhayi on the App Store, generate or regenerate all bundled voice clips
  while subscribed to a paid ElevenLabs plan that grants commercial rights (and keep billing
  records), or record licensed human voice talent.

Reads ELEVENLABS_API_KEY automatically from the project `.env` file before importing
the ElevenLabs SDK. Never embeds or prints the API key.

Usage:
  .venv/bin/python scripts/generate_elevenlabs_voices.py --dry-run
  .venv/bin/python scripts/generate_elevenlabs_voices.py --pending-only
  .venv/bin/python scripts/generate_elevenlabs_voices.py --overwrite
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from dotenv import load_dotenv

PROJECT_ROOT = Path(__file__).resolve().parent.parent
load_dotenv(PROJECT_ROOT / ".env")

from elevenlabs import ElevenLabs, VoiceSettings  # noqa: E402

MANIFEST_PATH = PROJECT_ROOT / "Jhayi" / "Resources" / "content_manifest.json"
OUT_DIR = PROJECT_ROOT / "Jhayi" / "Resources" / "Voices"

# Paid commercial ElevenLabs plan required before App Store distribution!
DEFAULT_FEMALE_VOICE_ID = "3Tw8C9N2okjMpXowdRPp"  # Maya (Lumi)
DEFAULT_MALE_VOICE_ID = "KtX1v8wBPOh9X9TWDPlB"    # Bodhi (Julian)
DEFAULT_MODEL_ID = "eleven_v4"
# As loud as the takes go without a limiter, which made them sound robotic. The app lowers its bells
# and ambience to match (SoundscapeEngine.voiceMatchGain).
TARGET_LUFS = -22.5
MAX_RETRIES = 4


def sha256_text(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def format_text_for_model(text: str, model_id: str) -> str:
    if model_id.startswith("eleven_v4"):
        return "[softly] [slowly] " + re.sub(r"\.\.\.\s*", "… [pause] ", text)
    if model_id.startswith("eleven_multilingual_v2") or model_id.startswith("eleven_flash_v2"):
        return re.sub(r"\.\.\.\s*", ' <break time="1.1s"/> ', text)
    return text


def build_voice_settings(model_id: str, speed: float) -> VoiceSettings:
    if model_id.startswith("eleven_v4"):
        return VoiceSettings(stability=0.8)
    return VoiceSettings(
        stability=0.70,
        similarity_boost=0.75,
        style=0.08,
        speed=speed,
        use_speaker_boost=True,
    )


def volume_filter(ffmpeg_bin: str, source: Path, target_lufs: float) -> str:
    """Measures the clip and returns one plain gain, held back where it would push a peak past -1.5 dB."""
    report = subprocess.run(
        [ffmpeg_bin, "-hide_banner", "-i", str(source), "-af", "loudnorm=print_format=json", "-f", "null", "-"],
        stderr=subprocess.PIPE, text=True, check=True,
    ).stderr
    measured = json.loads(report[report.rindex("{"):report.rindex("}") + 1])
    gain = min(target_lufs - float(measured["input_i"]), -1.5 - float(measured["input_tp"]))
    return f"volume={gain:.2f}dB"


def encode_aac(ffmpeg_bin: str, wav_path: Path, m4a_path: Path) -> None:
    if Path("/usr/bin/afconvert").exists():
        cmd = ["/usr/bin/afconvert", "-f", "m4af", "-d", "aac", "-b", "64000", str(wav_path), str(m4a_path)]
    else:
        # ffmpeg's default AAC coder overshoots on "s" sounds by up to 5 dB; the fast one does not.
        cmd = [
            ffmpeg_bin, "-y", "-v", "error", "-i", str(wav_path),
            "-c:a", "aac", "-aac_coder", "fast", "-b:a", "96k", str(m4a_path),
        ]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)


def normalize_and_transcode(source: Path, m4a_path: Path, target_lufs: float = TARGET_LUFS) -> None:
    """Brings speech to the target loudness and encodes it as AAC `.m4a`."""
    ffmpeg_bin = "/opt/homebrew/bin/ffmpeg" if Path("/opt/homebrew/bin/ffmpeg").exists() else "ffmpeg"
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp_wav:
        wav_path = Path(tmp_wav.name)
    try:
        subprocess.run(
            [
                ffmpeg_bin, "-y", "-v", "error", "-i", str(source),
                "-af", volume_filter(ffmpeg_bin, source, target_lufs),
                "-ar", "44100", "-ac", "1", str(wav_path),
            ],
            check=True,
        )
        encode_aac(ffmpeg_bin, wav_path, m4a_path)
    finally:
        wav_path.unlink(missing_ok=True)


def measure_duration(path: Path) -> float:
    out = subprocess.check_output(["/usr/bin/afinfo", str(path)], text=True)
    m = re.search(r"estimated duration:\s*([0-9.]+)\s*sec", out)
    if not m:
        raise RuntimeError(f"Could not measure duration for {path}")
    return round(float(m.group(1)), 2)


def synthesize_with_retry(
    client: ElevenLabs,
    *,
    text: str,
    voice_id: str,
    model_id: str,
    settings: VoiceSettings,
    mp3_path: Path,
) -> int:
    delay = 1.5
    for attempt in range(1, MAX_RETRIES + 1):
        try:
            with client.text_to_speech.with_raw_response.convert(
                text=text,
                voice_id=voice_id,
                model_id=model_id,
                output_format="mp3_44100_128",
                voice_settings=settings,
            ) as response:
                char_header = response.headers.get("x-character-count")
                reported = int(char_header) if (char_header and char_header.isdigit()) else 0
                with open(mp3_path, "wb") as f:
                    for chunk in response.data:
                        f.write(chunk)
                return reported
        except Exception as exc:
            if attempt == MAX_RETRIES:
                raise
            print(f"    Retry {attempt}/{MAX_RETRIES} after error: {exc} (waiting {delay:.1f}s)", file=sys.stderr)
            time.sleep(delay)
            delay *= 2.0
    return 0


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Generate Jhayi offline voice clips from content_manifest.json.")
    parser.add_argument("--only", choices=["both", "female", "male"], default="both")
    parser.add_argument("--female-voice", default=DEFAULT_FEMALE_VOICE_ID)
    parser.add_argument("--male-voice", default=DEFAULT_MALE_VOICE_ID)
    parser.add_argument("--model", default=DEFAULT_MODEL_ID)
    parser.add_argument("--speed", type=float, default=0.88)
    parser.add_argument("--cues", help="Comma-separated cue IDs to process.")
    parser.add_argument("--pending-only", action="store_true", help="Only synthesize cues marked audioBundled=false.")
    parser.add_argument("--overwrite", action="store_true", help="Regenerate even if clip exists and text hash matches.")
    parser.add_argument("--dry-run", action="store_true", help="Print plan and character count without calling API.")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    target_lufs = float(manifest.get("loudnessTargetLUFS", TARGET_LUFS))
    cues = manifest["cues"]

    selected_filter = {c.strip() for c in args.cues.split(",") if c.strip()} if args.cues else None
    teachers: list[tuple[str, str, str, str]] = []
    if args.only in ("both", "female"):
        teachers.append(("Maya", "maya", "female_", args.female_voice))
    if args.only in ("both", "male"):
        teachers.append(("Bodhi", "bodhi", "male_", args.male_voice))

    OUT_DIR.mkdir(parents=True, exist_ok=True)

    planned: list[tuple[dict, str, str, str, str, Path]] = []
    skipped = 0
    for cue in cues:
        cue_id = cue["id"]
        if selected_filter and cue_id not in selected_filter:
            continue
        if args.pending_only and cue.get("audioBundled"):
            skipped += len(teachers)
            continue

        current_hash = sha256_text(cue["text"])
        hash_changed = cue.get("textSHA256") != current_hash

        for label, key, prefix, voice_id in teachers:
            filename = cue.get("files", {}).get(key) or f"{prefix}{cue_id}.m4a"
            out_path = OUT_DIR / filename
            if out_path.exists() and not args.overwrite and not hash_changed:
                skipped += 1
                continue
            formatted = format_text_for_model(cue["text"], args.model)
            planned.append((cue, label, key, voice_id, formatted, out_path))

    total_chars = sum(len(item[4]) for item in planned)
    print(f"Manifest: {MANIFEST_PATH} ({len(cues)} cues)")
    print(f"Model:    {args.model} | Loudness target: {target_lufs} LUFS")
    print(f"Planned:  {len(planned)} clip(s) ({skipped} up-to-date, skipped) | {total_chars:,} chars")

    if args.dry_run or not planned:
        for cue, label, _, _, formatted, out_path in planned[:10]:
            print(f"  [plan] {out_path.name:<38} ({len(formatted):>3} chars) -> {label}")
        if len(planned) > 10:
            print(f"  ... and {len(planned) - 10} more")
        return 0

    if not os.environ.get("ELEVENLABS_API_KEY"):
        print("Error: ELEVENLABS_API_KEY not found in environment or .env.", file=sys.stderr)
        return 1

    client = ElevenLabs()
    settings = build_voice_settings(args.model, args.speed)
    reported_chars = 0

    with tempfile.TemporaryDirectory(prefix="jhayi_voices_") as tmp_dir:
        tmp_root = Path(tmp_dir)
        for idx, (cue, label, key, voice_id, formatted, out_path) in enumerate(planned, start=1):
            mp3_path = tmp_root / f"{cue['id']}_{key}.mp3"
            reported_chars += synthesize_with_retry(
                client,
                text=formatted,
                voice_id=voice_id,
                model_id=args.model,
                settings=settings,
                mp3_path=mp3_path,
            )
            normalize_and_transcode(mp3_path, out_path, target_lufs=target_lufs)
            mp3_path.unlink(missing_ok=True)
            dur = measure_duration(out_path)
            cue.setdefault("files", {})[key] = out_path.name
            if cue.get("durationSec") is None:
                cue["durationSec"] = {}
            cue["durationSec"][key] = dur
            cue["textSHA256"] = sha256_text(cue["text"])
            # Mark bundled once both voices exist on disk
            maya_ok = (OUT_DIR / cue["files"]["maya"]).exists()
            bodhi_ok = (OUT_DIR / cue["files"]["bodhi"]).exists()
            cue["audioBundled"] = maya_ok and bodhi_ok
            print(f"[{idx:>2}/{len(planned)}] {out_path.name:<38} {dur:5.2f}s ({label})")

    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"\nDone! Updated {MANIFEST_PATH.name}. Reported API characters: {reported_chars:,}.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
