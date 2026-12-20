#!/usr/bin/env python3
"""Writes assets/aimhold/holds.json: the same holds for the tests of each platform.

AimHold exists in Kotlin, Swift, and TypeScript. This script is a fourth implementation of the
rules in design/2026-12-20-implementation.md, section 1. The tests of each platform give the holds
of the file to their AimHold and compare each state, the progress, and the result.

A frame is [time, true azimuth, true altitude, center azimuth, center altitude, detected azimuth,
detected altitude, seen]. The true altitude is null for a landmark. "seen" is true if the camera
found the target or if the user tapped "It's in the ring".
"""

import json
import math
from pathlib import Path

HOLD_S, RING_DEG, STILL_DEG, ALTITUDE_GATE_DEG = 1.5, 4.0, 1.5, 5.0
GRACE_S, DRAIN_S, MIN_SAMPLES, MAX_SCATTER_DEG = 1.0, 3.0, 15, 1.5
DETECTED_FLOOR_DEG, AIMED_FLOOR_DEG, MAX_STEP_S = 0.3, 0.7, 0.1


def wrap180(deg):
    return (deg + 180) % 360 - 180


def vector(direction):
    az, alt = map(math.radians, direction)
    return (math.cos(alt) * math.sin(az), math.cos(alt) * math.cos(az), math.sin(alt))


def angle(a, b):
    a, b = vector(a), vector(b)
    cross = (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )
    dot = sum(x * y for x, y in zip(a, b))
    return math.degrees(math.atan2(math.hypot(*cross), dot))


def mean_direction(directions):
    x, y, z = (sum(c) for c in zip(*map(vector, directions)))
    return (
        math.degrees(math.atan2(x, y)),
        math.degrees(math.atan2(z, math.hypot(x, y))),
    )


def run(frames):
    """The state and the progress of each frame, and the result."""
    samples, steps = [], []
    progress, last, good, draining, result = 0.0, None, None, False, None
    for t, true_az, true_alt, c_az, c_alt, d_az, d_alt, seen in frames:
        before = t if last is None else last
        last = t
        center, detected = (c_az, c_alt), None if d_az is None else (d_az, d_alt)
        measured = detected or center
        problem = None
        if not seen or (detected and angle(detected, center) > RING_DEG):
            problem = "lost" if progress > 0 else "searching"
        elif true_alt is not None and abs(measured[1] - true_alt) > ALTITUDE_GATE_DEG:
            problem = "wrongHeight"
        elif not detected and samples:
            if angle(mean_direction([s[1] for s in samples]), center) > STILL_DEG:
                problem = "moving"
        if problem or draining:
            start = (
                before
                if draining
                else max(before, (before if good is None else good) + GRACE_S)
            )
            progress = max(0.0, progress - max(0.0, t - start) / DRAIN_S)
            steps.append((problem or "moving", progress))
            if progress == 0:
                samples, draining, good = [], False, None
            continue
        good = t
        progress = min(1.0, progress + min(MAX_STEP_S, t - before) / HOLD_S)
        samples.append((wrap180(true_az - measured[0]), measured, detected is not None))
        if progress < 1 - 1e-9 or len(samples) < MIN_SAMPLES:
            steps.append(("holding", progress))
            continue
        x = sum(math.cos(math.radians(s[0])) for s in samples)
        y = sum(math.sin(math.radians(s[0])) for s in samples)
        mean = math.degrees(math.atan2(y, x))
        altitude = (
            mean_direction([s[1] for s in samples])[1] if true_alt is None else true_alt
        )
        cosine = math.cos(math.radians(altitude))
        square = sum(wrap180(s[0] - mean) ** 2 for s in samples) / len(samples)
        scatter = math.sqrt(square) * cosine
        if scatter > MAX_SCATTER_DEG:
            draining = True
            steps.append(("moving", progress))
            continue
        error = math.hypot(
            DETECTED_FLOOR_DEG if all(s[2] for s in samples) else AIMED_FLOOR_DEG,
            scatter,
        )
        result = {
            "offsetDeg": mean % 360,
            "errorDeg": error,
            "varianceDeg2": (error / cosine) ** 2,
        }
        steps.append(("locked", 1.0))
        break
    return steps, result


def hold(seconds, at, rate=30.0, start=100.0):
    """The frames of `at(time since the start)` at a fixed rate."""
    frames = []
    for i in range(round(seconds * rate)):
        t = i / rate
        frames.append([start + t, *at(t)])
    return frames


def shake(t, size):
    """A shaking that is the same in each run."""
    return size * (math.sin(17 * t) + 0.6 * math.sin(41 * t + 1)) / 1.6


def holds():
    sun = (200.0, 30.0)
    still = lambda t: [*sun, 190, 30.5, 189, 30, True]  # noqa: E731
    gone = lambda t: [*sun, 190, 30.5, None, None, False]  # noqa: E731
    return {
        "still, detected": hold(1.8, still),
        "still, at 60 Hz": hold(1.8, still, rate=60),
        "still, with a tap": hold(1.8, lambda t: [*sun, 189, 30.4, None, None, True]),
        "across north": hold(
            1.8,
            lambda t: [1.0, 30, 359 + shake(t, 1.5), 30, 359.5 + shake(t, 1), 30, True],
        ),
        "shaky, detected": hold(
            1.8, lambda t: [*sun, 190, 30, 189 + shake(t, 1), 30, True]
        ),
        "shaky, with a tap": hold(
            1.8, lambda t: [*sun, 189 + shake(t, 0.8), 30, None, None, True]
        ),
        "a high target": hold(
            1.8, lambda t: [120, 64, 130, 63, 131 + shake(t, 2), 63.5, True]
        ),
        "the sky turns": hold(
            1.8, lambda t: [200 + t / 200, 30, 190, 30, 189, 30, True]
        ),
        "a landmark": hold(
            1.8, lambda t: [75, None, 80 + shake(t, 0.5), 8, None, None, True]
        ),
        "gone for a moment": hold(3, lambda t: gone(t) if 0.8 < t < 1.55 else still(t)),
        "gone for long": hold(5, lambda t: gone(t) if t > 0.8 else still(t)),
        "gone, and back later": hold(
            5, lambda t: gone(t) if 0.8 < t < 2.5 else still(t)
        ),
        "outside the ring": hold(2, lambda t: [*sun, 180, 30, 189, 30, True]),
        "at a wrong height": hold(2, lambda t: [*sun, 190, 36, 189, 36, True]),
        "a pan with a tap": hold(
            3, lambda t: [*sun, 180 + 4 * t, 30, None, None, True]
        ),
        "too much scatter": hold(
            2.5,
            lambda t: [*sun, 190, 30, 189 + (3 if int(t * 5) % 2 else -2.5), 30, True],
        ),
        "one long frame": hold(0.4, still)
        + [[109.0 + i / 30, *still(0)[0:]] for i in range(12)],
        "found later": hold(
            1.8,
            lambda t: [
                *sun,
                189,
                30,
                *((None, None) if t < 0.9 else (189.2, 30)),
                True,
            ],
        ),
        "found for a part": hold(
            1.8,
            lambda t: [
                *sun,
                189,
                30,
                *((189.2, 30) if t < 0.9 else (None, None)),
                True,
            ],
        ),
    }


def rounded(value):
    return round(value, 5) if isinstance(value, float) else value


def main():
    cases = []
    for name, frames in holds().items():
        frames = [[rounded(v) for v in f] for f in frames]
        steps, result = run(frames)
        states = [
            [i, s] for i, (s, _) in enumerate(steps) if i == 0 or steps[i - 1][0] != s
        ]
        progress = [
            [i, rounded(p)]
            for i, (_, p) in enumerate(steps)
            if i % 10 == 9 or i == len(steps) - 1
        ]
        cases.append(
            {
                "name": name,
                "frames": frames[: len(steps)],
                "states": states,
                "progress": progress,
                "result": result and {k: round(v, 6) for k, v in result.items()},
            }
        )
    path = Path(__file__).parent.parent / "assets" / "aimhold" / "holds.json"
    path.parent.mkdir(exist_ok=True)
    lines = ",\n".join("  " + json.dumps(c, separators=(",", ":")) for c in cases)
    path.write_text('{"holds": [\n' + lines + "\n]}\n")


if __name__ == "__main__":
    main()
