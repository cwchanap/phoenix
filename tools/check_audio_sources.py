#!/usr/bin/env python3
"""Check the source WAV format, duration and peak for ambience and story audio."""

from array import array
import sys
import wave
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
# File, channels, sample rate, frames, exclusive peak limit.
SOURCES = [
    ("river-ambience.wav", 1, 22050, 110250, 0.30),
    ("rain-ambience.wav", 1, 22050, 110250, 0.30),
    ("message-ping.wav", 2, 44100, 35280, 1.0),
    ("story-wind.wav", 2, 44100, 441000, 1.0),
    ("music-mystery.wav", 2, 44100, 1323000, 1.0),
]


def fail(path: Path, message: str) -> None:
    print(f"FAIL {path.name}: {message}", file=sys.stderr)
    sys.exit(1)


def main() -> None:
    for name, channels, rate, frames, peak_limit in SOURCES:
        path = REPO / "assets/audio" / name
        if not path.is_file():
            fail(path, "missing WAV, restore the DVC asset")
        with wave.open(str(path), "rb") as w:
            if w.getnchannels() != channels:
                fail(path, f"expected {channels} channel(s)")
            if w.getsampwidth() != 2:
                fail(path, "must be 16-bit PCM")
            if w.getframerate() != rate:
                fail(path, f"must be {rate} Hz")
            if w.getnframes() != frames:
                fail(path, f"must be exactly {frames} frames")
            samples = array("h", w.readframes(frames))
        if len(samples) != frames * channels:
            fail(path, "truncated PCM data")
        if sys.byteorder != "little":
            samples.byteswap()
        peak = max(map(abs, samples)) / 32768.0
        rms = (sum(s * s for s in samples) / len(samples)) ** 0.5 / 32768.0
        if peak == 0 or peak >= peak_limit:
            fail(path, f"peak {peak:.4f} must be above zero and below {peak_limit:.2f}")
        print(f"OK {path.name}: peak {peak:.4f} rms {rms:.5f}")


if __name__ == "__main__":
    main()
