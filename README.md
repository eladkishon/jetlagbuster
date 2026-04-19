# jetlagbuster

A jet lag planner for iOS + watchOS that builds your circadian-adjustment plan from
the same peer-reviewed protocols Timeshifter uses — **Burgess (2011)**, Roach &
Sargent (2019), and the Lockley/Eastman line of work — and shows you, hour by hour,
when to seek light, when to sleep, when to skip caffeine, and when (optionally) to
take melatonin.

The app is **open-source under the MIT license**. Every assumption the planner makes
is visible in the "Why this plan" sheet (tap the lab-vase icon on any plan), with
the citation right next to the number.

> Built solo by Elad Kishon. Email: elad.kishon@gmail.com

## What it does

- **Burgess-protocol planner.** For each trip, computes departure-tz CBTmin and
  emits 4-hour seek-light / avoid-light (= sleep) windows on either side, per the
  phase-response curve. Direction (east advance / west delay) flips which side
  gets which.
- **In-flight rule that doesn't lie to you.** The classic "stay awake all night
  on a westward red-eye" advice ignores that the body is in deep sleep mode and
  the cabin is already dark. This planner anchors the in-flight windows to the
  body's *current* clock (origin-tz CBTmin) and tells you to sleep when the
  protocol actually wants you to avoid light — which on a westward red-eye is
  the post-CBTmin chunk of the flight, exactly when sleep is most natural.
- **Soothing visual timeline.** Continuous sky-color gradient flowing across the
  hours (one warm peach hue used for both sunrise AND sunset so they read as
  one wash, pale lavender at night, faint stars on deep night). Sticky day
  bands. One time column on the left for where-you-are-today.
- **Apple Watch companion.** Current and next action card + the full upcoming
  plan as colored capsule pills.
- **No tracking, no accounts, no servers.** Trips and profile live in local
  SwiftData (with App Group share for the Watch). Flight-number lookup uses
  Kiwi.com's public Tequila API.

## Why open-source?

Three reasons:

1. **Trust.** This is a sleep/health intervention. You should be able to read
   exactly which window the algorithm picked and why. The whole planner is
   `JetLagCore/Sources/JetLagCore/Algorithm/Planner.swift` — it fits on your
   screen.
2. **Citation-first.** Every constant in the planner has a `// Burgess 2011`
   or similar comment pointing at the source. PRs that improve the protocol
   accuracy (with citations) are very welcome.
3. **Marketing-free.** No paywalled "premium plan" hiding the actually
   useful logic.

## Repository layout

```
JetLagCore/             # Pure Swift package: planner, models, math.
                        # No UIKit. No SwiftUI. ~600 LOC + tests.
JetLagBusterApp/        # iOS app: SwiftUI views, persistence, settings.
JetLagBusterWatch/      # watchOS app.
JetLagBusterTests/      # XCTest target.
fastlane/               # Build + upload lanes (beta to TestFlight, frame
                        # screenshots, deliver metadata).
```

The algorithm has unit tests covering the four flight shapes
(westward red-eye, westward day flight, eastward overnight, eastward
day-haul) plus regression tests for "no .nap and .seekLight overlap"
and "caffeine-avoid precedes every nap." Run with:

```bash
cd JetLagCore && swift test
```

## How the algorithm decides what to recommend

Three references, all primary sources:

- **Burgess HJ (2011).** *Using Bright Light and Melatonin to Reduce Jet Lag.*
  In *Behavioral Treatments for Sleep Disorders*, Ch. 16. Elsevier.
  → 4-hour windows on either side of CBTmin; CBTmin = wake − 3h; melatonin
  0.5 mg at 10h before CBTmin (= ~5h before bedtime).
- **Roach GD, Sargent C (2019).** *Interventions to Minimize Jet Lag After
  Westward and Eastward Flight.* Frontiers in Physiology.
  → confirms the in-flight rule anchors to **departure-tz** CBTmin.
- **Eastman CI, Burgess HJ (2009).** *How to Travel the World Without Jet
  Lag.* Sleep Medicine Clinics. → daily shift caps (~1.5 h/day east with
  optimal light, ~2 h/day west).

Plus the principle from Lockley (Timeshifter chief scientist):

> *Sleep equals dark, as far as the circadian clock is concerned. If you
> sleep at a time when you should be seeing light, you will shift your
> circadian clock in the wrong direction and make jet lag worse.*

So the planner never tells you to "sleep if you're tired" inside a
seek-light window. Sleep falls in the avoid-light window or in the
flexible-rest gap between PRC windows — never as background noise.

## Building from source

Requires Xcode 26+ and macOS Tahoe (iOS 26 SDK).

```bash
git clone https://github.com/eladkishon/jetlagbuster.git
cd jetlagbuster
open JetLagBuster.xcodeproj
```

Pick the `JetLagBuster` scheme + an iOS 26 simulator → Run.

To run tests on the planner:

```bash
cd JetLagCore && swift test
```

To ship to TestFlight (only useful if you have the signing identity):

```bash
fastlane beta
```

## Contributing

Issues and PRs welcome. Particularly interested in:

- **Better solar estimation** — current sunrise/sunset markers use a coarse
  monthly-northern-hemisphere fallback. A real solar calculator (or per-IATA
  lat/long) would let the markers be accurate everywhere.
- **Multi-leg / round-trip support.**
- **Arrival-activity anchor** — "I have a meeting at 9 am day 1" should
  bias the schedule.
- **More citations** — if you find a protocol detail backed by stronger
  evidence than what's currently coded, open a PR with the source.

Please keep the algorithm changes citation-first. If a number changes,
the comment next to it should say where the new number came from.

## License

MIT — see [LICENSE](LICENSE).
