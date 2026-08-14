#!/usr/bin/env python3
"""Generate FSRS-6 conformance vectors from py-fsrs, the reference implementation.

DEV-TIME ONLY. Nothing here ships: the app has no Python, no network and no
build step that runs this. It exists because `app/lib/src/domain/srs/fsrs/`
holds a hand-patched Dart port of an algorithm nobody can eyeball for
correctness, and the only honest way to claim the port matches is to replay the
reference implementation's own numbers through it.

Why not the Dart package's own tests? Because `fsrs` 2.0.1 hardcodes
expectations computed from the OLD FSRS-5-era default weights. Our P3 patch
replaces those weights with py-fsrs 6.3.2's retuned set, so every one of those
expectations is wrong for us — and "fixing" them by pasting in whatever our port
happens to print would be inventing the answer and calling it a test.

Usage:

    python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
    .venv/bin/python generate_vectors.py \\
        ../../app/test/srs/fixtures/fsrs_vectors.json

Requires Python 3.10+ (py-fsrs 6.x uses `match`). Output is deterministic —
fuzzing is off and no timestamp is written — so regenerating against the same
py-fsrs version produces a byte-identical file and any diff is a real change.
"""

from __future__ import annotations

import json
import sys
from datetime import datetime, timedelta, timezone
from importlib.metadata import version
from pathlib import Path

from fsrs import Card, Rating, Scheduler, State
from fsrs.scheduler import DEFAULT_PARAMETERS

# Fixed, arbitrary, and in UTC. py-fsrs rejects a naive datetime, and a fixed
# instant keeps the vectors reproducible; nothing in FSRS depends on the wall
# clock beyond the elapsed time between reviews, which is varied explicitly.
REVIEW_AT = datetime(2026, 3, 15, 9, 0, 0, tzinfo=timezone.utc)

LEARNING_STEPS = (timedelta(minutes=1), timedelta(minutes=10))
RELEARNING_STEPS = (timedelta(minutes=10),)

# Steps 2 and 1 respectively are unreachable with the step ladders above; they
# are included because the algorithm has an explicit branch for a card carrying
# a step from a longer ladder (a user who reconfigured their steps), and an
# unreachable-today branch is exactly the kind of thing a port gets wrong.
STATES = (
    ("Learning", 0),
    ("Learning", 1),
    ("Learning", 2),
    ("Review", None),
    ("Relearning", 0),
    ("Relearning", 1),
)

# Spread across the interesting parts of the curve: below the 1-day floor, the
# first-review neighbourhood, and a mature card.
STABILITIES = (0.5, 3.26, 55.5)

# The extremes matter because difficulty is clamped to [1, 10] and the P2 patch
# changes where mean reversion pulls toward.
DIFFICULTIES = (1.0, 5.7, 10.0)

# 0 exercises the same-day short-term branch (which is what P1 patches); the
# rest walk the long-term branch out to a month.
ELAPSED_SECONDS = (0, 3600, 86400, 2592000)

RATINGS = (Rating.Again, Rating.Hard, Rating.Good, Rating.Easy)


def scheduler() -> Scheduler:
    return Scheduler(
        parameters=DEFAULT_PARAMETERS,
        desired_retention=0.9,
        learning_steps=LEARNING_STEPS,
        relearning_steps=RELEARNING_STEPS,
        maximum_interval=36500,
        # Off, always. Fuzz is a random ±5-15% on review intervals; with it on,
        # "the port matches" would be untestable.
        enable_fuzzing=False,
    )


def case(
    sched: Scheduler,
    *,
    state: str,
    step: int | None,
    stability: float | None,
    difficulty: float | None,
    rating: Rating,
    elapsed_seconds: int | None,
) -> dict:
    last_review = (
        None if elapsed_seconds is None else REVIEW_AT - timedelta(seconds=elapsed_seconds)
    )

    card = Card(
        card_id=0,
        state=getattr(State, state),
        step=step,
        stability=stability,
        difficulty=difficulty,
        # Never read by review_card; set to the review instant so the object is
        # well-formed.
        due=REVIEW_AT,
        last_review=last_review,
    )

    after, _ = sched.review_card(card=card, rating=rating, review_datetime=REVIEW_AT)

    return {
        "before": {
            "state": state,
            "step": step,
            "stability": stability,
            "difficulty": difficulty,
            "elapsedSeconds": elapsed_seconds,
        },
        "rating": rating.name,
        "after": {
            "state": after.state.name,
            "step": after.step,
            "stability": after.stability,
            "difficulty": after.difficulty,
            "intervalSeconds": int((after.due - REVIEW_AT).total_seconds()),
        },
    }


def build_cases(sched: Scheduler) -> list[dict]:
    cases: list[dict] = []

    # First reviews: no stability, no difficulty, no last review. This is the
    # branch our `fresh` state always takes, and the one P4 guards.
    for step in (0, 1):
        for rating in RATINGS:
            cases.append(
                case(
                    sched,
                    state="Learning",
                    step=step,
                    stability=None,
                    difficulty=None,
                    rating=rating,
                    elapsed_seconds=None,
                )
            )

    for state, step in STATES:
        for stability in STABILITIES:
            for difficulty in DIFFICULTIES:
                for elapsed_seconds in ELAPSED_SECONDS:
                    for rating in RATINGS:
                        cases.append(
                            case(
                                sched,
                                state=state,
                                step=step,
                                stability=stability,
                                difficulty=difficulty,
                                rating=rating,
                                elapsed_seconds=elapsed_seconds,
                            )
                        )

    return cases


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2

    sched = scheduler()
    payload = {
        "_comment": (
            "GENERATED by tools/fsrs-vectors/generate_vectors.py from py-fsrs, "
            "the reference implementation. Do not hand-edit: a hand-edited "
            "expectation is not a test."
        ),
        "pyFsrsVersion": version("fsrs"),
        "parameters": list(DEFAULT_PARAMETERS),
        "desiredRetention": sched.desired_retention,
        "learningStepsSeconds": [int(s.total_seconds()) for s in LEARNING_STEPS],
        "relearningStepsSeconds": [int(s.total_seconds()) for s in RELEARNING_STEPS],
        "maximumInterval": sched.maximum_interval,
        "enableFuzzing": sched.enable_fuzzing,
        "cases": build_cases(sched),
    }

    out = Path(sys.argv[1])
    out.parent.mkdir(parents=True, exist_ok=True)

    # One case per line: the header stays readable and a regenerated file diffs
    # case by case instead of as one 200KB blob.
    head = json.dumps(
        {k: v for k, v in payload.items() if k != "cases"},
        ensure_ascii=False,
        indent=2,
    )
    body = ",\n".join(
        "    " + json.dumps(c, ensure_ascii=False, sort_keys=True)
        for c in payload["cases"]
    )
    out.write_text(
        head[: head.rindex("}")].rstrip() + ',\n  "cases": [\n' + body + "\n  ]\n}\n"
    )

    print(f"wrote {len(payload['cases'])} cases to {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
