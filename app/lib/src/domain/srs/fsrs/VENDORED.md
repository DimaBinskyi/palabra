# Vendored: FSRS-6

`fsrs_algorithm.dart` is a **copy**, not a dependency.

## Provenance

| | |
|---|---|
| Upstream package | [`fsrs`](https://pub.dev/packages/fsrs) **2.0.1**, by open-spaced-repetition |
| Upstream file | `lib/fsrs.dart` (1062 lines) |
| Reference implementation | [`py-fsrs`](https://pypi.org/project/fsrs/) **6.3.2** — the algorithm's home |
| Licence | MIT, `Copyright (c) 2022 Open Spaced Repetition` |
| Notice shipped to users | `app/assets/legal/MIT-fsrs.txt`, registered in `main.dart` |

## Why vendored

`fsrs` is not in `pubspec.yaml` and must not be added.

1. **The port needs patching.** Five behavioural differences separate dart-fsrs
   2.0.1 from py-fsrs 6.3.2, and every one of them changes real schedules. A
   package dependency can only be patched by forking it anyway; a file in the
   tree is a fork that is honest about being one.
2. **MIT obliges us to ship the notice either way.** Copying the file does not
   add an obligation, it makes the existing one visible.
3. **The scheduler is the product.** This is the code that decides when a user
   sees a word for the next ten years. It should be readable in the repository
   that ships it, with its deviations marked in the source.

The trade is that upstream fixes do not arrive automatically. The re-sync recipe
below is what makes that trade affordable.

## The five patches

Each is marked in the source as `// PALABRA-PATCH Pn:`. They exist to make the
Dart file agree with **py-fsrs 6.3.2**, which is the reference implementation
and the one `test/srs/fixtures/fsrs_vectors.json` was generated from.

### P1 — the short-term stability floor includes Hard

`_shortTermStability` clamps the multiplier to `>= 1.0` for
`[hard, good, easy]`, where upstream dart clamps only `[good, easy]`.

Upstream py fix: [py-fsrs PR #155](https://github.com/open-spaced-repetition/py-fsrs/pull/155),
released in py-fsrs 6.3.2.

Measured, not assumed. Good followed by Hard one minute later:

| weights | unpatched | patched |
|---|---|---|
| dart-fsrs 2.0.1 defaults (S = 3.2602) | S → **1.6644** | S → 3.2602 |
| py-fsrs 6.3.2 weights, ours (S = 2.3065) | S → **1.3334** | S → 2.3065 |

Unpatched, answering a card a second time in the same session and being a little
slow **halves its stability**. Palabra requeues a failed card at `index + 4`
within the session by design, so this is not an edge case — it is the normal
path for every word the user is currently struggling with, and it would punish
them for the extra practice.

`palabra_scheduler_test.dart` pins it: `S_after >= S_before` for a same-day
Hard.

### P2 — the mean-reversion target is unclamped

`_initialDifficulty(Rating, {bool clamp = true})`, and `_nextDifficulty` calls
it with `clamp: false`. Upstream dart has no parameter and always clamps.

py-fsrs 6.3.2 `scheduler.py`:

```python
def _initial_difficulty(self, *, rating: Rating, clamp: bool) -> float: ...
arg_1 = self._initial_difficulty(rating=Rating.Easy, clamp=False)
```

With the P3 weights, `D0(Easy)` unclamped is **-4.7716**; clamped it is 1.0.
That value is the anchor every difficulty update reverts toward, so clamping it
first does not merely round a number — it moves the attractor of the whole
difficulty series by 5.77, on every review, forever. (Under upstream's older
weights `D0(Easy)` is +2.4824 and inside the clamp range, which is why the bug
was invisible in dart-fsrs's own tests.)

### P3 — py-fsrs 6.3.2's retuned FSRS-6 weights

`defaultParameters` is replaced wholesale with py-fsrs 6.3.2's
`DEFAULT_PARAMETERS`. dart-fsrs 2.0.1 still carries the previous generation's
numbers. Keeping them would mean shipping one implementation's weights while
claiming conformance to another's; the two diverge from the very first review
(initial stability for Good: 3.2602 vs 2.3065).

`fsrs_conformance_test.dart` asserts the constant is literal-equal to the
`parameters` array in the generated vector file, so the two can never drift
apart silently.

### P4 — the first-review guard is `||`, not `&&`

```dart
if (card.stability == null || card.difficulty == null) {   // was &&
```

py-fsrs: `if card.stability is None or card.difficulty is None:`. A card with
exactly one of the pair set is not a first review under upstream's `&&`, so it
falls into the short-term branch and dereferences the null one — `card.difficulty!`
throws. This is the branch every one of our `fresh` units takes on its first
review, so it is load-bearing, not defensive.

### P5 — `Random?` on the public constructor

Upstream exposes the generator only through
`@visibleForTesting Scheduler.customRandom`. Production wiring needs it too: a
review session has to be reproducible from a seed for any scheduling bug to be
reproducible at all, and calling a `@visibleForTesting` member from `lib/`
raises `invalid_use_of_visible_for_testing_member`. The factory is removed and
`math.Random? random` added to the constructor; `_fuzzRandom` becomes `final`.

## Known upstream difference NOT patched

`getCardRetrievability` returns 0 only when `lastReview == null`; py-fsrs also
returns 0 when `stability is None`, where the Dart version would throw on
`card.stability!`. It is left alone because the vendored file must stay
diffable, and because the branch is unreachable from Palabra: `PalabraScheduler.retrievability`
returns 0 for a null stability before the call is made, and inside `reviewCard`
the P4 guard has already assigned a stability.

## Re-syncing with upstream

The patches are deliberately small, numbered and commented so that a diff
against a new upstream release shows exactly what is ours.

```sh
# 1. Fetch the release you want to move to.
dart pub cache add fsrs -v <new-version>

# 2. See what changed upstream, ignoring our header and patches.
diff -u ~/.pub-cache/hosted/pub.dev/fsrs-<new-version>/lib/fsrs.dart \
        app/lib/src/domain/srs/fsrs/fsrs_algorithm.dart

# 3. Apply upstream's changes, keeping every `// PALABRA-PATCH Pn:` block.
#    Delete a patch ONLY if the diff shows upstream has adopted it; say so here.

# 4. Regenerate the conformance vectors against the matching py-fsrs release
#    and update `requirements.txt` if it moved.
cd tools/fsrs-vectors
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
.venv/bin/python generate_vectors.py ../../app/test/srs/fixtures/fsrs_vectors.json

# 5. The vectors are the acceptance test.
cd ../../app && flutter test test/srs/
```

Do not reformat the vendored file to house style, and do not add features to it.
Anything Palabra-specific — the two due predicates, day-snapping, the
`FsrsMemory` boundary — lives in `../palabra_scheduler.dart`, which is the only
file permitted to import this one.
