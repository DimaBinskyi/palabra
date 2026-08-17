#!/usr/bin/env python3
"""Generates the two answer-feedback sounds in app/assets/sounds/.

Run from the repository root:

    python3 tools/sounds/generate.py

The WAV files are COMMITTED — this script is here so they are reproducible and
so the sound design is arguable as code rather than as two opaque binaries. It
has no dependencies beyond the standard library, in keeping with the rest of
`tools/`.

Why synthesised at all, rather than a system sound or a downloaded sample:

* iOS has no "success"/"failure" system sound. `SystemSoundType.click` maps to
  the keyboard click and `.tick` to the picker tick; `.alert` is ignored on
  mobile entirely. Two near-identical clicks cannot say "right" and "wrong".
* Nothing in this app may reach the network, at build time or at runtime, and a
  sample pulled off a sound library would also carry a licence to track.

The design follows the product's voice, which forbids the whole reward/punish
frame. So neither of these is a fanfare or a buzzer: both are short, quiet
two-note figures a couple of hundred milliseconds long — a rising fourth for
right, a falling minor third for wrong. The interval carries the meaning, which
is why the wrong sound is not merely lower or louder but *falling*: that reads as
"no" in every musical tradition the target user has heard, without reading as
"bad".
"""

from __future__ import annotations

import math
import os
import struct
import wave

SAMPLE_RATE = 44_100
OUT_DIR = os.path.join("app", "assets", "sounds")

# Both sounds sit well under the loudest thing the phone will play. A correction
# cue that makes a person on a bus jump is one they will turn off.
CORRECT_PEAK = 0.30
WRONG_PEAK = 0.26

# Equal temperament, A4 = 440. Named rather than numeric so the intervals below
# can be read as intervals.
E5 = 659.26
A5 = 880.00
G4 = 392.00
E4 = 329.63


def envelope(position: float, attack: float = 0.06, decay: float = 4.5) -> float:
    """A short linear attack into an exponential decay.

    The attack is what keeps the note from clicking: a sine that starts at full
    amplitude on sample zero is a step change, and a step change is a click on
    every speaker ever made. The decay shape is what makes it read as a struck
    note rather than as a test tone.
    """
    if position < attack:
        return position / attack
    return math.exp(-decay * (position - attack) / (1 - attack))


def note(frequency: float, seconds: float, peak: float) -> list[float]:
    """One note: a sine plus a quiet second partial, under [envelope]."""
    count = int(SAMPLE_RATE * seconds)
    samples = []
    for index in range(count):
        position = index / count
        phase = 2 * math.pi * frequency * index / SAMPLE_RATE
        # The partial is 12% of the fundamental — enough to give the tone a body
        # on a phone speaker, which reproduces almost nothing below ~500Hz.
        value = math.sin(phase) + 0.12 * math.sin(2 * phase)
        samples.append(peak * envelope(position) * value / 1.12)
    return samples


def figure(notes: list[tuple[float, float]], peak: float, overlap: float) -> list[float]:
    """Two notes, the second beginning before the first has finished.

    The overlap is what makes this one gesture instead of two beeps.
    """
    rendered = [note(frequency, seconds, peak) for frequency, seconds in notes]
    starts = [0]
    for index, (_, seconds) in enumerate(notes[:-1]):
        starts.append(starts[index] + int(SAMPLE_RATE * seconds * (1 - overlap)))

    total = max(start + len(body) for start, body in zip(starts, rendered))
    mixed = [0.0] * total
    for start, body in zip(starts, rendered):
        for offset, value in enumerate(body):
            mixed[start + offset] += value
    return mixed


def fade_out(samples: list[float], seconds: float = 0.008) -> list[float]:
    """Guarantees the file ends at zero, whatever the decay left behind."""
    count = min(len(samples), int(SAMPLE_RATE * seconds))
    for index in range(count):
        samples[len(samples) - count + index] *= 1 - index / count
    return samples


def write(name: str, samples: list[float]) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, name)
    with wave.open(path, "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SAMPLE_RATE)
        handle.writeframes(
            b"".join(
                struct.pack("<h", int(max(-1.0, min(1.0, value)) * 32_767))
                for value in samples
            )
        )
    print(f"{path}: {os.path.getsize(path)} bytes")


def main() -> None:
    # A rising perfect fourth. Short, bright, over before the next card.
    write(
        "correct.wav",
        fade_out(figure([(E5, 0.085), (A5, 0.170)], CORRECT_PEAK, overlap=0.25)),
    )
    # A falling minor third, lower and a touch slower. It says "no" without
    # saying "bad" — this app never scolds, and a buzzer is a scolding.
    write(
        "wrong.wav",
        fade_out(figure([(G4, 0.105), (E4, 0.210)], WRONG_PEAK, overlap=0.20)),
    )


if __name__ == "__main__":
    main()
