# AI Workflow Showcase — SKY STACKERS

*For the Best AI-Powered Workflow Story bonus. This is an honest account of how Sky Stackers was built by a human directing an AI agent — what each side actually did, how the work was verified, and where the workflow's limits showed.*

**Play:** https://sky-stackers.pages.dev · **Code:** https://github.com/Tobexrail/sky-stackers · **Video:** https://youtu.be/xnUpiZ-F0_U

## The setup

Sky Stackers was built by **Tobex** (Toba Apanisile) directing an AI agent, **Mate**, between 7 and 11 December 2026, for Category 3 (Event Mini Game) of the Cloud9 x JetBrains hackathon. All Sky Stackers code was written during the hackathon period, from 7 December 2026 onward. Godot 4.7.2 and the JetBrains IDEs are third-party tools, not original work.

The division of labour was explicit from the start:

- **Tobex owned the decisions.** He wrote the master brief (game design, exact scoring tiers, the seven-stage sequence), chose between concepts, playtested every build, reviewed recordings, ran his own checks on his phone, and formally approved — or withheld approval from — each stage. Nothing proceeded to the next stage without his explicit go-ahead.
- **The agent owned the execution.** Writing the GDScript, the headless test suite, and the browser regression tests; exporting and deploying preview builds; producing stage recordings; and documenting each stage in build notes with exact numbers, verification evidence, and known limits.

This is not "AI generated a game from a prompt." It is closer to a director/engineer relationship: a human with a brief and veto power, and an agent that has to prove each increment works before it is allowed to build the next one.

## The workflow: seven approval gates

The brief fixed the sequence in advance and forbade building the whole game in one pass:

1. **Core stacking** — prototype only; Tobex playtests whether the mechanic is enjoyable before anything else exists.
2. **Combo scoring** — streak multipliers, tolerance tuning, feedback.
3. **Special mechanics** — Golden/Speed platforms, power-ups, milestones.
4. **Sky World visuals** — day-to-night progression, environment, camera.
5. **Menus and progression** — menu, tutorial, pause, settings, results, leaderboard.
6. **Procedural audio** — synthesised music and SFX.
7. **Final deployment and submission preparation.**

Each stage followed the same loop: build only that stage's scope → verify (headless tests + real-browser regression on desktop and mobile) → deliver a playable build and a recording with a written report → **stop and wait**. Approval was a real gate, not a formality:

- Stage 1 was **not approved** after Tobex's first playtest. Placed platforms floated 150 px above the tower, cut pieces fell too fast to read, the portrait layout was poor, and grade feedback was unclear. The agent fixed exactly those issues — no Stage 2 features smuggled in — and re-verified.
- Stage 2 needed **two refinement rounds** (vertical composition; then explicit persistence proof) and was only formally approved after Tobex independently confirmed on his own phone that the best score survived a browser refresh.
- Stage 5 had a **pre-approval check pass** specified by Tobex (pause behaviour, tutorial completeness, settings persistence, regression) that had to pass in full before Stage 6 was authorised.
- Stage 6 was approved only after Tobex **listened to the audio on a real device** — because, as documented below, the agent could prove signal existed but could not hear the mix.

## Iteration is part of the story

Sky Stackers was the fourth concept. Three earlier games — **C9 Reflex** (aim trainer), **Spot-Kick Showdown** (penalty shootout), and **Core Meltdown** (arcade survival) — were each built to a playable, browser-verified state, playtested by Tobex, and rejected. An agent optimising for "task complete" would have polished the first one. The human's job in this workflow was judgement: recognising that verified-and-working is not the same as fun, and being willing to discard working code three times. The agent's job was to make each attempt cheap enough, and each verdict evidence-based enough, that discarding was possible. The pipeline proven on the rejected games (GDScript, HTML5 export, browser regression, static hosting) is what let the fourth game move fast.

## Verification discipline: no unverified claims

The standing rule was that nothing could be claimed unless it had actually been checked, and the build notes record evidence — including failures — rather than conclusions:

- **Headless test suite** growing with the game: 79 checks at Stage 1 to **817 passed / 0 failed** at Stage 6, covering geometry, scoring, combo tiers, special-platform rules, power-up inventory, sky phases, leaderboard, settings, tutorial, pause, persistence, and audio synthesis. Early on, a deliberately broken assertion confirmed the test runner exits 1 on failure — the suite itself was tested.
- **Real-browser regression** every stage, desktop 1280×720 and mobile portrait 390×844 with touch, asserting 0 page errors, 0 console errors, 0 failed requests. Stage 6: **14/14 desktop, 11/11 mobile**. Final Stage 7 regression: 817 headless checks passed / 0 failed on the final build; browser regression on the local production export passed desktop 13/13 (audio/specials) + 5/5 (settings persistence, tutorial replay, abandon dialog, pause) and mobile 6/6 (main flow) + 11/11 (audio/specials), with 0 page errors, 0 console errors and 0 failed requests in every completed run; the live site's index.pck is byte-identical to the production export (151,680 bytes).
- **Recordings** of real gameplay delivered with each stage so Tobex reviewed what players would actually see, not a description of it.
- **Exact numbers, recorded once.** All tuning lives in one config file, and the build notes state the values and why they were chosen (for example, why platform speed was reassessed and deliberately left unchanged at Stage 2, with difficulty coming from width-scaled tolerances instead).

### Bugs the tests caught (examples)

- **Floating platforms (Stage 1 refinement):** the survivor kept its travel height, sitting 150 px above the tower. Fixed by deriving the landed position from the platform below (gap exactly 0), now asserted after every grade of placement.
- **Pity-rule alternation (Stage 3):** forced special platforms came out Golden, Golden, Speed instead of alternating, because an early return skipped the alternation flip. Found by headless tests, fixed, regression-covered.
- **Sky World placement/recycling (Stage 4):** clouds initially covered only part of the screen, elements drifting off the top never recycled, and palette interpolation had float-noise endpoint errors. All caught headlessly; gradient banding was caught by eye in a screenshot and fixed with a single interpolated quad.
- **Esc-resume bug (Stage 5):** pressing Esc to resume instantly re-paused, because one keypress reached two input handlers in sequence. Found in browser testing, fixed by marking the input handled, verified headlessly and in the browser.
- **BEST persistence (Stage 2):** rather than asserting the best score persisted, it was proven explicitly — set a record, restart, full page reload, confirm the same BEST on desktop and mobile — and then independently confirmed by Tobex on his phone before approval.

Test-harness bugs were treated as seriously as game bugs and labelled honestly: several browser-test failures across stages were traced to the harness (pixel-sampling windows, colour collisions between menu panels and platform colours, device-scale-factor input offsets), fixed in the tests with game code untouched, and recorded as such. The distinction matters — "the test was wrong" is only credible if it is documented when it happens.

## Honest limits of the workflow

- **The agent cannot hear.** Headless browser testing has no audio-capture path, so Stage 6 could prove — via an analyser tapped into the page's audio output — that the menu was exactly silent before PLAY, live signal (0.03–0.33) flowed after PLAY, and pause silenced it again; and headless checks proved every synthesised stream's format, duration, and levels. What it could not prove is how the mix sounds to a human. That judgement stayed with Tobex, listening on a real device, and Stage 6 approval waited for it. (A related trap was documented: Godot's master-bus peak meter reads −200 dB in the web export even while real signal flows, so it must never be used as silence evidence.)
- **The agent cannot feel fun.** Three verified games were rejected on playtest feel. Automated checks can prove a placement grades correctly; only the human could say the game was worth finishing. The stage gates exist precisely to put that judgement where it belongs.
- **Tool limits were documented, not papered over.** IntelliJ IDEA has no GDScript plugin, so `.gd` files are plain text there; Rider is the Godot-capable JetBrains IDE. The submission says exactly that (see `jetbrains-tool-usage.md`) instead of implying IDE features that were never used.
- **Verification has a cost.** Browser regression under software rendering is slow, and one Stage 4 verification approach (a full automated climb to night) was abandoned after repeated multi-hour runs in favour of a shorter, targeted check approved by Tobex — sky states driven directly, camera framing verified with a seeded tower, and the phase logic pinned headlessly. The caveats of the shorter check (for example, twilight pinned by tests rather than screenshotted as a distinct phase) were recorded rather than hidden.

## What this workflow produced

A complete one-button arcade game in a single link — menu, tutorial, combo scoring, special platforms, power-ups, a day-to-night Sky World, pause, results, local Top 10 leaderboard, settings, and fully procedural music and sound — with all art drawn in code, all audio synthesised in code, 817 headless tests, and desktop + mobile browser regression at every stage. No invented traction, users, or testimonials are claimed anywhere in the submission materials; every number in them traces back to the build notes.

The transferable lesson: an AI agent is most useful not when it is trusted, but when it is **gated** — small scopes, explicit approval, evidence before claims, and a human who keeps the judgement calls. Sky Stackers is the fourth game this workflow built. It is the first one that survived being played.

## JetBrains in the workflow

JetBrains tooling was in the loop from day one. IntelliJ IDEA Ultimate 2026.3.1 first opened and indexed the project on 7 December 2026 and generated the genuine `.idea/` configuration committed in this repository. Rider 2026.3.1, with its bundled Godot/GDScript plugins, provided real GDScript syntax highlighting and was activated under the hackathon All Products Pack licence on 8 December 2026. The honest limit is part of the story: IDEA has no GDScript plugin, so `.gd` files are plain text there; Rider is the Godot-capable IDE. Full evidence is in `jetbrains-tool-usage.md`.

## Final polish, 13 December 2026

After submission preparation, Tobex chose to fix two cosmetic issues rather than ship as-is: power-up button labels were made readable at desktop width and a missing leaderboard glyph was replaced. The final build passed **825 headless tests** with desktop and mobile regression clean, and the submission links were later switched to the Cloudflare Pages copy at https://sky-stackers.pages.dev.
