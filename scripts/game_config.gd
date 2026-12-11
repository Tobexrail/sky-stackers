class_name GameConfig
extends RefCounted

## SKY STACKERS — Stage 1 tuning. Single source of truth for every gameplay
## number so Stage 2 playtesting can retune without hunting through scripts.
## No magic numbers in gameplay code: read them from here.

# --- Viewport / world ---
const VIEWPORT_WIDTH: float = 1280.0
const VIEWPORT_HEIGHT: float = 720.0
const WORLD_CENTER_X: float = 640.0

# --- Platforms ---
const BASE_WIDTH: float = 280.0
const PLATFORM_HEIGHT: float = 36.0
# Vertical gap between the top edge of the tower and the bottom edge of
# the moving platform WHILE IT TRAVELS (so the platform centre sits
# PLATFORM_HEIGHT + GAP above the tower-top platform's centre). Travel
# only: the moment a drop resolves, StackMath lands the survivor FLUSH
# on the platform below (survivor bottom edge == previous top edge,
# gap == 0) — the spawn offset is never the final placement position.
# Refinement round 2 (8 Dec playtest): the old 150 left a 150 px air gap
# between the tower top and the travelling platform, which Tobex read as
# the platform floating far above the tower even on a fresh run. Now 36
# — exactly one platform height — so the platform hovers just above the
# tower, ready for placement. Desktop: mover spans screen y 348-384,
# tower top 420, HUD ends ~135; portrait: mover top ~416, tower top 449.
const PLATFORM_GAP: float = 36.0
# The moving platform reverses when either edge reaches these world-x limits.
const PLAY_MIN_X: float = 80.0
const PLAY_MAX_X: float = 1200.0

# --- Movement ---
# --- Movement ---
# Reassessed in Stage 2 and deliberately UNCHANGED: base 220 px/s proved
# approachable in the 7 Dec playtest (a frame is ~3.7 px, so the 10 px
# Perfect window is +/-3 frames early on), and the ramp (+12/level,
# cap 520) already makes late play tense. The new difficulty pressure
# comes from the width-scaled tolerances + the narrowing tower, which is
# fairer than raw speed — a faster base would punish low heights, which
# the brief forbids. Speed ramps gently with tower height: BASE +
# PER_LEVEL * height, capped.
const BASE_SPEED: float = 220.0
const SPEED_PER_LEVEL: float = 12.0
const MAX_SPEED: float = 520.0

# --- Placement grading (Stage 2: tolerances scale with the platform
# BELOW, so narrow towers stay challenging — Stage 1's absolute 10/36 px
# made every surviving placement on a 20 px platform grade GOOD/PERFECT.
# At width >= 40 px (Perfect) / >= 72 px (Good) the Stage 1 values still
# hold, so the early game feels exactly as playtested. The bands shrink
# only as the tower narrows: width 20 -> Perfect 5 px, Good 10 px, so an
# offset of 11+ on a 20 px platform is NORMAL again instead of GOOD.
# The grade function takes the base width and clamps:
#   perfect_tol = clamp(width * 0.25, 5, 10)
#   good_tol    = clamp(width * 0.50, 10, 36)
# The 5 px Perfect floor keeps a Perfect reachable (a sub-frame window
# would be luck, not skill); the 10 px Good floor keeps Good meaningful
# on the narrowest survivable platforms.
const PERFECT_TOLERANCE_MAX_PX: float = 10.0
const PERFECT_TOLERANCE_MIN_PX: float = 5.0
const PERFECT_WIDTH_FRACTION: float = 0.25
const GOOD_TOLERANCE_MAX_PX: float = 36.0
const GOOD_TOLERANCE_MIN_PX: float = 10.0
const GOOD_WIDTH_FRACTION: float = 0.5

# --- Scoring ---
# Base points per grade. Perfect points are multiplied by the combo
# multiplier (see COMBO below); Good/Normal always pay their flat base
# points and reset the combo.
const SCORE_PERFECT: int = 250
const SCORE_GOOD: int = 150
const SCORE_NORMAL: int = 100

# --- Combo multiplier (brief §4, exact tiers) ---
# Consecutive Perfect placements only. Applied to Perfect points only:
# streak 1-2 -> x1 (250), 3-4 -> x1.5 (375), 5-7 -> x2 (500),
# 8-11 -> x3 (750), 12+ -> x4 (1000). Any Good or Normal placement resets
# the streak to 0. All products are whole numbers (250 x 1.5 = 375).
const COMBO_TIER_X15_MIN: int = 3
const COMBO_TIER_X2_MIN: int = 5
const COMBO_TIER_X3_MIN: int = 8
const COMBO_TIER_X4_MIN: int = 12
const COMBO_MULT_X1: float = 1.0
const COMBO_MULT_X15: float = 1.5
const COMBO_MULT_X2: float = 2.0
const COMBO_MULT_X3: float = 3.0
const COMBO_MULT_X4: float = 4.0
# A streak of this length or more counts as a "hot" combo: gold HUD label
# and the stronger snap pulse / bigger float text.
const COMBO_HOT_MIN: int = 3

# --- Input ---
# Ignore drop inputs for this long after a drop. A touch on the web export
# arrives as both a touch event and an emulated mouse event; without this
# the second event would instantly drop the freshly spawned platform.
const INPUT_DEBOUNCE_MS: int = 150

# --- Falling cut pieces ---
# Slow enough to be seen: a piece falls ~900 px in ~1.7 s (was ~0.8 s at
# gravity 1500 — too fast to appreciate, per the 7 Dec playtest). The pop
# lifts it visibly off the tower first; the spin is slight, not wild.
const FALL_GRAVITY: float = 650.0
const FALL_POP_X: float = 60.0
const FALL_POP_Y: float = -120.0
const FALL_SPIN: float = 1.6
# A falling piece is freed after it has dropped this far below its spawn y.
const FALL_KILL_DISTANCE: float = 900.0
# Fade out over this many px before the kill line, so the piece vanishes
# gradually instead of popping out of existence.
const FALL_FADE_DISTANCE: float = 350.0

# --- Portrait layout ---
# Landscape is primary; on a portrait viewport the camera zooms in so the
# platforms read at a usable size instead of shrinking to ~85 px wide.
const PORTRAIT_ZOOM: float = 1.5
# How far inside the visible camera span the moving platform may travel.
# Small on purpose: the platform's edge may sit ~4 px inside the screen
# edge at the extremes, so at full tower width (280) the platform can still
# reach a centre offset of ~283 px — just past the 280 px needed for a
# complete miss. A bigger margin would make the game unloseable on
# portrait while the tower is wide.
const PORTRAIT_TRAVEL_MARGIN: float = 4.0

# --- Camera ---
# The camera target sits this far above the tower-top edge. Refinement
# (8 Dec playtest): the old 260 pushed the tower top to screen y 620/720
# (86% down) on desktop, leaving the top ~60% of the screen empty sky.
# With 60 the tower top sits at 360+60 = 420 (58%) and the moving
# platform's top edge at 360+60-72 = 348 (48%) — clear of the HUD
# (which ends ~135 px) and with ~8 tower levels visible below the top.
# Portrait (zoom 1.5, stretch ~0.305) scales the same way: tower top at
# 422+60*0.457 = 449 (53%), moving platform top at 416 (49%), HUD ends
# ~120. The camera still follows the tower top as it grows, so the
# framing stays constant at any height. Do not raise this again without
# re-checking both viewports: the tower top must stay in the middle band.
# (The 72 in the mover math is PLATFORM_GAP 36 + PLATFORM_HEIGHT 36:
# the mover's top edge sits one gap + one platform above the tower top.)
const CAMERA_LEAD_Y: float = 60.0
const CAMERA_SMOOTHING: float = 5.0

# --- Game over ---
# Delay before the game-over panel appears, so the missed platform is seen
# starting to fall first.
const GAME_OVER_PANEL_DELAY: float = 0.7

# --- Persistence ---
const SAVE_PATH: String = "user://sky_stackers_save.json"
# Stage 5: tutorial completion (separate file so the best-score save
# format is untouched; old saves simply have no progress file).
const PROGRESS_PATH: String = "user://sky_stackers_progress.json"
# Stage 5: local Top 10 leaderboard (score + height per entry).
const LEADERBOARD_PATH: String = "user://sky_stackers_leaderboard.json"
# Stage 5: settings (music/SFX volumes + mutes). Stage 6 wires these
# values to the real audio buses (AudioManager.apply_settings).
const SETTINGS_PATH: String = "user://sky_stackers_settings.json"
# Stage 5: leaderboard keeps the 10 best runs; a 0-score run is never
# recorded (a first-drop miss is not a leaderboard entry).
const LEADERBOARD_MAX: int = 10
# Stage 5: settings defaults and clamps.
const SETTINGS_MUSIC_DEFAULT: int = 80
const SETTINGS_SFX_DEFAULT: int = 80
const SETTINGS_VOLUME_MIN: int = 0
const SETTINGS_VOLUME_MAX: int = 100
# Stage 6 audio: all music and SFX are synthesised in code as 16-bit
# PCM (AudioManager). No audio files, no licensed audio.
const AUDIO_MIX_RATE: int = 22050
const AUDIO_MUSIC_BPM: float = 132.0
const AUDIO_MUSIC_BARS: int = 8
# Music sits 8 dB under the SFX so the track never drowns the cues;
# -80 dB is silence (volume 0 or muted).
const AUDIO_MUSIC_BASE_DB: float = -8.0
const AUDIO_SILENCE_DB: float = -80.0
# Edge fade at both ends of the music loop so the loop point is seamless.
const AUDIO_LOOP_FADE_S: float = 0.08
# Stage 5: tutorial step fallbacks — the tutorial can never stall:
# step 1 (Perfect) advances after 2 non-Perfect placements, step 2
# (overhang cut) after 2 placements without a cut.
const TUTORIAL_FALLBACK_PLACEMENTS: int = 2

# --- Colours (cheerful cartoon palette; cycles with tower height) ---
const PLATFORM_COLORS: Array[Color] = [
	Color("#FF6B6B"), Color("#FFB020"), Color("#4ECB71"), Color("#4D96FF"),
	Color("#A855F7"), Color("#FF6BCB"), Color("#2EC4B6"),
]
const BASE_COLOR: Color = Color("#5A6B7C")
const GROUND_COLOR: Color = Color("#7EC850")
const TEXT_COLOR: Color = Color.WHITE
const TEXT_SHADOW: Color = Color(0.1, 0.2, 0.3, 0.85)
const PERFECT_TEXT_COLOR: Color = Color("#FFD94D")

# --- Placement feedback (issue 4: grades must read at a glance) ---
# Distinct colour per grade, used for the floating points text AND the
# brief flash on the placed platform itself.
const GRADE_PERFECT_COLOR: Color = Color("#FFD94D")  # gold
const GRADE_GOOD_COLOR: Color = Color("#4ECB71")     # green
const GRADE_NORMAL_COLOR: Color = Color("#8FA8BF")   # slate blue-grey
# Floating feedback: Perfect is biggest and lingers longest, Normal is
# smallest and briefest — size + duration reinforce the colour.
const FLOAT_PERFECT_FONT: int = 40
const FLOAT_GOOD_FONT: int = 34
const FLOAT_NORMAL_FONT: int = 28
const FLOAT_PERFECT_LIFE: float = 1.5
const FLOAT_GOOD_LIFE: float = 1.2
const FLOAT_NORMAL_LIFE: float = 1.1
# A Perfect on a hot combo (multiplier above x1) reads bigger and lingers
# longer, so a high combo feels rewarding instead of identical to the
# first Perfect. The float text also prints the multiplier (Main).
const FLOAT_PERFECT_COMBO_FONT: int = 48
const FLOAT_PERFECT_COMBO_LIFE: float = 1.8

# --- Stage 3: special platforms ---
# A special platform is a normal placement with a bonus: it grades and
# cuts exactly like an ordinary platform (same tolerances, same combo
# rules), but landing it adds a FLAT bonus on top of the placement's
# points. The bonus is deliberately NOT multiplied by the combo: a
# Perfect on a Golden at streak 3 pays 375 (250 x 1.5) + 500 = 875, so
# the combo still matters and the bonus never dwarfs skilled play.
# A Good/Normal on a special pays its flat grade points + the bonus and
# still resets the combo, exactly like an ordinary Good/Normal.
const GOLDEN_BONUS: int = 500
const SPEED_BONUS: int = 200
# Specials only start once the player has the basics down, and never on
# a critically narrow tower (width < 60): a fast platform on a 30 px
# tower would be a coin flip, not a decision. Never two specials in a
# row, never back-to-back with each other — the roll below is only
# consulted when the previous platform was ordinary.
const GOLDEN_MIN_HEIGHT: int = 6
const SPEED_MIN_HEIGHT: int = 8
const SPECIAL_MIN_TOWER_WIDTH: float = 60.0
# Roll (0..1) per eligible spawn: < 0.075 Golden, 0.075..0.15 Speed
# (Speed only from height 8). So at most ~15% of eligible spawns are
# special — about one every 6-7 placements — which is "infrequent"
# without ever feeling absent.
const SPECIAL_GOLDEN_ROLL: float = 0.075
const SPECIAL_SPEED_ROLL: float = 0.15
# Fairness guarantee ("pity"): after 10 eligible spawns without a
# special, the next eligible spawn IS special (alternating Golden /
# Speed). The player is never starved of specials by bad luck, and the
# browser tests can rely on one appearing within ~10 eligible spawns.
const SPECIAL_PITY_AFTER: int = 10
# A Speed platform travels this much faster than an ordinary platform
# at the same height. 1.6x is noticeably quicker without being unfair:
# at height 8 the base speed is ~316 px/s, so a Speed platform runs at
# ~506 px/s — still under the 520 cap and still timeable.
const SPEED_PLATFORM_FACTOR: float = 1.6
const GOLDEN_COLOR: Color = Color("#FFB800")   # deep gold, distinct from the Perfect text gold
const SPEED_COLOR: Color = Color("#FF5722")    # orange-red

# --- Stage 3: power-ups ---
# Both are earned only (never bought, never dropped at random), limited
# to 3 charges each, and MANUALLY activated — they assist skill, never
# remove the challenge. Inventory persists across in-game restarts
# (a restart must not wipe what the player earned), but the slow-mo
# timer and the milestone/streak grant flags reset with each run.
const POWERUP_MAX_INVENTORY: int = 3
# Slow Motion: the moving platform runs at half speed for 6 s, affecting
# whatever platform is active during the window (including one that
# spawns mid-effect). 0.5x for 6 s is about one placement's worth of
# breathing room — enough to save a run, not enough to cruise.
const SLOW_MO_FACTOR: float = 0.5
const SLOW_MO_DURATION: float = 6.0
# Width Boost: widens the CURRENT moving platform by 40 px, capped at
# the 280 base width. The benefit is twofold: a wider platform is a
# more forgiving target, and a PERFECT placement keeps the full width
# (perfect snap), so a precise player can win back up to 40 px of tower
# width. It cannot widen the tower directly — the survivor is still
# the overlap with the platform below — so it rewards precision
# instead of handing back width for free.
const WIDTH_BOOST_AMOUNT: float = 40.0
# Height milestones: every 10 levels the player gets +250 points and one
# charge of whichever power-up they have FEWER of (tie -> Slow Motion),
# so the inventory stays balanced instead of stacking one type. If both
# are already at the cap, the charge converts to +250 extra points.
const MILESTONE_EVERY: int = 10
const MILESTONE_POINTS: int = 250
# Perfect-streak rewards, one-time per run per threshold: streak 5 ->
# Width Boost, streak 8 -> Slow Motion, streak 12 -> one of each. A
# grant at the cap converts to +250 points, same as milestones.
const STREAK_REWARD_WIDTH: int = 5
const STREAK_REWARD_SLOW: int = 8
const STREAK_REWARD_BOTH: int = 12
const POWERUP_FULL_POINTS: int = 250
# --- Stage 4: Sky World ---
# The sky progresses through four phases as the tower grows. Bands are
# deliberately tight enough that a good run sees night: a live-event
# player plays for minutes, not an hour, and the day->night climb is
# the visual reward for building high. Each transition blends over 4
# heights centred on 12 / 24 / 36, so there is never a hard cut:
#   day 0-9, blend 10-14, sunset 14-21, blend 22-26,
#   twilight 26-33, blend 34-38, night 38+.
# phase_for_height (SkyWorld) returns 0.0 day, 1.0 sunset, 2.0 twilight,
# 3.0 night, with fractional values mid-blend; palettes lerp by it.
const SKY_BLEND_CENTRES: Array[int] = [12, 24, 36]
const SKY_BLEND_WIDTH: float = 4.0
const SKY_PHASE_TOP: Array[Color] = [
	Color("#3D8FD1"),  # day: cheerful blue
	Color("#5B4B8A"),  # sunset: dusky purple
	Color("#1F2A4A"),  # twilight: deep blue
	Color("#0B1026"),  # night: near-black blue
]
const SKY_PHASE_BOTTOM: Array[Color] = [
	Color("#BFE8FF"),  # day: pale horizon
	Color("#FF9E57"),  # sunset: orange horizon
	Color("#7A5A8C"),  # twilight: dusky purple horizon
	Color("#1E2A4A"),  # night: dark blue horizon
]
# Cloud tints (modulate) per phase: white by day, warm at sunset, dusky
# at twilight, dark blue-grey at night. Alpha fades a little at night so
# clouds read as faint shapes instead of bright blobs on a dark sky.
const SKY_CLOUD_TINT: Array[Color] = [
	Color("#FFFFFF"), Color("#FFD9C0"), Color("#9A8BB5"), Color("#33405E"),
]
const SKY_CLOUD_ALPHA: Array[float] = [0.95, 0.9, 0.75, 0.55]
# Island tints per phase (modulate): same idea, slightly darker than the
# clouds so islands read as nearer, heavier objects.
const SKY_ISLAND_TINT: Array[Color] = [
	Color("#FFFFFF"), Color("#E8C9A8"), Color("#6B6B8C"), Color("#232C44"),
]
# Environment population caps. Nodes are created once in SkyWorld._ready
# and reused (recycled when they scroll off-screen) — nothing is spawned
# or freed during play, so there is no per-frame allocation in the hot
# paths. Counts are small on purpose: the tower is the star, and a phone
# under SwiftShader must stay smooth.
const SKY_MAX_CLOUDS: int = 8
const SKY_MAX_ISLANDS: int = 4
const SKY_MAX_BIRDS: int = 3
# Parallax ("worldness"): 1.0 = fixed in the world (scrolls past at full
# camera rate), 0.0 = fixed to the screen. Clouds are distant (slow),
# islands mid-distance, birds near-world (they fly through the world).
const SKY_CLOUD_PARALLAX: float = 0.35
const SKY_ISLAND_PARALLAX: float = 0.6
const SKY_BIRD_PARALLAX: float = 0.85
# Horizontal drift (world px/s): clouds wander slowly, islands barely,
# birds cross briskly. Drift is scaled by 1/zoom in SkyWorld so screen
# speed is the same on desktop and portrait.
const SKY_CLOUD_DRIFT_MIN: float = 6.0
const SKY_CLOUD_DRIFT_MAX: float = 14.0
const SKY_ISLAND_DRIFT_MIN: float = 2.0
const SKY_ISLAND_DRIFT_MAX: float = 5.0
const SKY_BIRD_SPEED_MIN: float = 50.0
const SKY_BIRD_SPEED_MAX: float = 90.0
# Birds only fly while the sky is light enough to see them (phase < 2.5:
# day, sunset, early twilight). At night they are gone and the stars are
# out instead — a small touch that sells the day->night progression.
const SKY_BIRD_MAX_PHASE: float = 2.5
const SKY_BIRD_SPAWN_MIN_S: float = 3.0
const SKY_BIRD_SPAWN_MAX_S: float = 8.0
# Sun: upper right by day, sinking toward the horizon at sunset, gone by
# twilight. Moon: upper left, fading in through twilight, full at night.
# Positions are screen offsets from the camera centre (world px at zoom 1).
const SKY_SUN_DAY_POS: Vector2 = Vector2(330.0, -270.0)
const SKY_SUN_SET_POS: Vector2 = Vector2(330.0, -40.0)
const SKY_SUN_RADIUS: float = 46.0
const SKY_MOON_POS: Vector2 = Vector2(-310.0, -250.0)
const SKY_MOON_RADIUS: float = 34.0
const SKY_STAR_COUNT: int = 48

# Announcement banner: each special / milestone / reward announcement
# shows this long, then the next queued one takes over. Announcements
# never pause gameplay and never overlap the play area.
const ANNOUNCE_LIFE: float = 2.5
