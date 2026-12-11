class_name StackController
extends Node2D

## Owns the tower, the moving platform, placement, scoring and the round
## lifecycle. Placement math lives in StackMath (pure, tested); power-up
## inventory and earn rules live in PowerUpManager (pure-ish, tested);
## this node only applies results to the scene. All placement math is in
## world coordinates, so the camera (view-only) can never disturb it.
##
## Signals let Main wire HUD / save / game-over without touching internals.
## Stage 3 signals (special_spawned / milestone_reached / streak_reward /
## powerup_activated) carry announcements; Main formats them.

signal placed(grade: int, points: int, at: Vector2)
signal game_over(score: int, height: int)
signal special_spawned(kind: int)
signal milestone_reached(height: int, granted: Dictionary)
signal streak_reward(streak: int, granted: Dictionary)
signal powerup_activated(kind: String)

var score: int = 0
var height: int = 0  # successfully placed platforms (base platform = 0)
var round_over: bool = false
# Stage 2 combo: consecutive Perfect placements this run. Only Perfects
# increment it; any Good or Normal resets it to 0. best_combo is the
# longest streak reached this run (shown on the game-over panel).
var combo_streak: int = 0
var best_combo: int = 0
# Stage 5: total Perfect placements this run (shown on the results
# screen). Only Perfects increment it; Good/Normal/miss never do.
var perfect_count: int = 0

var top_platform: Platform = null
var active_platform: Platform = null

# Stage 3: power-up inventory and the active Slow Motion timer. The
# inventory persists across in-game restarts (a restart must not wipe
# what the player earned); restart() resets only the per-run grant
# flags and the timer, via powerups.reset_run().
var powerups := PowerUpManager.new()

# What the last placement was, for Main's bonus float text. A special
# platform grades and cuts exactly like an ordinary one — the bonus is
# a flat extra on top of the placement's points (see GameConfig).
var last_placed_special: int = StackMath.Special.NONE
var last_placed_bonus: int = 0
# Stage 6: how many overhang pieces the last placement cut away (0
# when the placement was a Perfect or covered the whole platform).
# Main plays the falling-fragment sound when this is above 0.
var last_cut_count: int = 0

# Half of the camera-visible world width, set every frame by Main (0 = no
# clamp, i.e. landscape: the full play area is visible). On portrait the
# camera zooms in, so the moving platform's travel is clamped to what the
# player can actually see instead of sliding off-screen.
var visible_half_width: float = 0.0

# Test switch: when false, every spawn is an ordinary platform. The
# baseline regression tests set this so their expected scores stay
# deterministic (a Golden/Speed bonus would otherwise change them).
# The game itself always runs with specials on.
var specials_enabled: bool = true

var _spawn_dir: int = 1  # alternates so the moving platform starts from a different side each level
var _rng := RandomNumberGenerator.new()
# Stage 3 spawn fairness: whether the previous platform was special
# (never two in a row) and how many eligible spawns have passed without
# one (the pity guarantee — see _decide_special_kind).
var _last_special: bool = false
var _eligible_since_special: int = 0
var _pity_next_golden: bool = false


func _ready() -> void:
	_rng.randomize()
	_spawn_base()


func _process(delta: float) -> void:
	# Stage 3: tick the Slow Motion timer and recompute the active
	# platform's speed factor every frame, so a Slow Motion started
	# mid-flight slows the platform immediately and its expiry restores
	# full speed mid-flight too. The factor combines the platform's own
	# kind (Speed platforms run 1.6x) with Slow Motion (0.5x).
	powerups.tick(delta)
	if active_platform != null and not round_over:
		var f: float = 1.0
		if active_platform.kind == StackMath.Special.SPEED:
			f *= GameConfig.SPEED_PLATFORM_FACTOR
		if powerups.slow_mo_active():
			f *= GameConfig.SLOW_MO_FACTOR
		active_platform.speed_factor = f


## Multiplier for the current combo streak (x1 when no combo is active).
func combo_multiplier() -> float:
	return StackMath.combo_multiplier_for_streak(combo_streak)


## World y of the top edge of the tower (for the camera target).
func tower_top_y() -> float:
	if top_platform == null:
		return 0.0
	return top_platform.position.y - GameConfig.PLATFORM_HEIGHT * 0.5


## Stage 3: spend one Slow Motion charge. Returns false (nothing
## consumed) with no charges, while Slow Motion is already active, or
## when the round is over / no platform is active.
func activate_slow_mo() -> bool:
	if round_over or active_platform == null:
		return false
	if not powerups.try_activate_slow_mo():
		return false
	powerup_activated.emit(PowerUpManager.KIND_SLOW)
	return true


## Stage 3: spend one Width Boost charge and widen the ACTIVE moving
## platform by 40 px (capped at the 280 base width). Returns false
## (nothing consumed) with no charges, when the round is over / no
## platform is active, or when the platform is already at max width
## (activating then would waste a charge). The widened platform keeps
## its kind and colour; its travel limits are recomputed for the new
## width and its position clamped into them.
func activate_width_boost() -> bool:
	if round_over or active_platform == null:
		return false
	if active_platform.width >= GameConfig.BASE_WIDTH:
		return false
	if not powerups.try_spend_width_boost():
		return false
	var p: Platform = active_platform
	var new_width: float = minf(p.width + GameConfig.WIDTH_BOOST_AMOUNT, GameConfig.BASE_WIDTH)
	p.setup(new_width, p.color, p.kind)
	_apply_travel_limits(p)
	powerup_activated.emit(PowerUpManager.KIND_WIDTH)
	return true


## Drop the active platform and resolve the placement. Returns a Dictionary
## with "dropped" (bool) plus, on a real drop, "grade", "points" and
## "bonus" (the special-platform bonus, 0 for ordinary platforms).
## No-ops (returns dropped=false) when the round is over or no platform is
## active, so stray/double inputs are harmless.
func drop_active_platform() -> Dictionary:
	if round_over or active_platform == null:
		return {"dropped": false}
	var moving: Platform = active_platform
	active_platform = null
	var result: Dictionary = StackMath.compute_placement(moving.rect(), top_platform.rect())
	if bool(result["missed"]):
		_handle_miss(moving)
		return {"dropped": true, "grade": StackMath.Grade.MISS, "points": 0, "bonus": 0}

	var grade: int = int(result["grade"])
	var survivor: Rect2 = result["survivor"]
	# Stage 2 combo: only Perfects build the streak, and only Perfect
	# points are multiplied. A Good or Normal pays its flat base points
	# and resets the streak to 0 (brief §4).
	var points: int
	if grade == StackMath.Grade.PERFECT:
		combo_streak += 1
		best_combo = maxi(best_combo, combo_streak)
		perfect_count += 1
		points = StackMath.points_for_perfect(combo_streak)
	else:
		combo_streak = 0
		points = StackMath.points_for_grade(grade)
	# Stage 3 special bonus: flat, added on top of the grade points,
	# never multiplied by the combo. A Perfect on a Golden at streak 3
	# pays 375 + 500 = 875; a Good on a Golden pays 150 + 500 = 650
	# and still resets the combo.
	var bonus: int = StackMath.special_bonus(moving.kind)
	points += bonus
	last_placed_special = moving.kind
	last_placed_bonus = bonus
	score += points
	height += 1

	# Stage 3 rewards, checked on every placement (after height/streak
	# are updated so the new values are what grant). Milestone points
	# and cap-overflow points go straight into the score; the grants
	# are signalled so Main can announce them. Both can fire on the
	# same placement (e.g. height 10 with a streak of 5) — the HUD
	# announcement queue shows them one after the other.
	var milestone: Dictionary = powerups.grant_for_milestone(height)
	if int(milestone["slow_mo"]) > 0 or int(milestone["width"]) > 0 or int(milestone["points"]) > 0:
		score += int(milestone["points"])
		milestone_reached.emit(height, milestone)
	var streak_grant: Dictionary = powerups.grant_for_streak(combo_streak)
	if int(streak_grant["slow_mo"]) > 0 or int(streak_grant["width"]) > 0 or int(streak_grant["points"]) > 0:
		score += int(streak_grant["points"])
		streak_reward.emit(combo_streak, streak_grant)

	# Resize the moving platform into the survivor. The survivor's y is the
	# landed (flush) position from StackMath — its bottom edge sits exactly
	# on the previous platform's top edge, so the tower is one connected
	# stack with no vertical gaps between consecutive platforms.
	moving.width = survivor.size.x
	moving.position = survivor.get_center()
	moving.setup(moving.width, moving.color, moving.kind)
	moving.state = Platform.State.PLACED
	# Grade feedback: Perfect gets the strong snap pulse, Good/Normal a
	# gentler landing squash; every placement flashes its grade colour.
	# A Perfect on a hot combo (multiplier above x1) gets the bigger
	# combo pulse so a high streak feels rewarding, not identical to the
	# first Perfect.
	moving.grade_flash(StackMath.grade_color(grade))
	if grade == StackMath.Grade.PERFECT:
		if combo_multiplier() > GameConfig.COMBO_MULT_X1:
			moving.combo_pulse()
		else:
			moving.snap_pulse()
	else:
		moving.soft_pulse()
	top_platform = moving

	# Animate each cut-away overhang falling; they are visual only.
	var cuts: Array = result["cuts"]
	last_cut_count = cuts.size()
	for c in cuts:
		var cut_rect: Rect2 = c
		_spawn_cut_piece(cut_rect, moving.color, survivor.get_center().x)

	placed.emit(grade, points, moving.position)
	_spawn_moving()
	return {"dropped": true, "grade": grade, "points": points, "bonus": bonus}


## Clean reset for a new run: free every platform (including falling
## fragments) and rebuild the base. queue_free is deferred, so the old
## platforms vanish at frame end and never interact with the new tower.
## Stage 3: the power-up INVENTORY persists across restarts (a restart
## must not wipe earned charges); only the per-run grant flags and the
## Slow Motion timer reset, plus the special-spawn fairness state.
func restart() -> void:
	for child in get_children():
		if child is Platform:
			child.queue_free()
	score = 0
	height = 0
	combo_streak = 0
	best_combo = 0
	perfect_count = 0
	round_over = false
	top_platform = null
	active_platform = null
	last_placed_special = StackMath.Special.NONE
	last_placed_bonus = 0
	last_cut_count = 0
	_last_special = false
	_eligible_since_special = 0
	_pity_next_golden = false
	powerups.reset_run()
	_spawn_base()


func _spawn_base() -> void:
	var base := Platform.new()
	base.setup(GameConfig.BASE_WIDTH, GameConfig.BASE_COLOR)
	# Base centre sits half a platform above y=0, so its bottom edge is the ground line.
	base.position = Vector2(GameConfig.WORLD_CENTER_X, -GameConfig.PLATFORM_HEIGHT * 0.5)
	base.state = Platform.State.PLACED
	add_child(base)
	top_platform = base
	_spawn_moving()


func _spawn_moving() -> void:
	var w: float = top_platform.width
	var kind: int = _decide_special_kind()
	var col: Color
	match kind:
		StackMath.Special.GOLDEN:
			col = GameConfig.GOLDEN_COLOR
		StackMath.Special.SPEED:
			col = GameConfig.SPEED_COLOR
		_:
			col = _color_for_height(height)
	var p := Platform.new()
	p.setup(w, col, kind)
	p.state = Platform.State.MOVING
	p.move_speed = _speed_for_height(height)
	p.move_dir = _spawn_dir
	_spawn_dir = -_spawn_dir
	_apply_travel_limits(p)
	# Start at the edge we are moving away from, so the platform sweeps in.
	var start_x: float = p.min_center_x if p.move_dir > 0 else p.max_center_x
	p.position = Vector2(
		start_x,
		top_platform.position.y - GameConfig.PLATFORM_HEIGHT - GameConfig.PLATFORM_GAP
	)
	add_child(p)
	active_platform = p
	_last_special = kind != StackMath.Special.NONE
	if kind != StackMath.Special.NONE:
		# Announced by Main (banner + effect text) BEFORE the player
		# can drop it — the announcement fires at spawn, never after.
		special_spawned.emit(kind)


## Decide which special platform (if any) spawns next. The per-spawn
## roll lives in StackMath; the pity guarantee lives here because it
## needs run state. Eligibility: height >= 6, tower at least 60 px
## wide, previous platform ordinary. After 10 eligible spawns without
## a special, the next eligible spawn IS special (alternating Golden /
## Speed, Golden first — Speed is never forced below height 8).
func _decide_special_kind() -> int:
	if not specials_enabled:
		return StackMath.Special.NONE
	var eligible: bool = height >= GameConfig.GOLDEN_MIN_HEIGHT and top_platform.width >= GameConfig.SPECIAL_MIN_TOWER_WIDTH and not _last_special
	if not eligible:
		return StackMath.Special.NONE
	if _eligible_since_special >= GameConfig.SPECIAL_PITY_AFTER:
		_eligible_since_special = 0
		# Flip the alternation FIRST, before the height check, so the
		# sequence stays strictly alternating (Golden, Speed, Golden, ...)
		# even when a pity below height 8 is forced to Golden — the
		# forced Golden consumes its turn in the alternation instead of
		# shifting it, so the next pity is a Speed as the player expects.
		_pity_next_golden = not _pity_next_golden
		if height < GameConfig.SPEED_MIN_HEIGHT:
			return StackMath.Special.GOLDEN
		return StackMath.Special.GOLDEN if _pity_next_golden else StackMath.Special.SPEED
	var kind: int = StackMath.decide_special(height, top_platform.width, _last_special, _rng.randf())
	if kind == StackMath.Special.NONE:
		_eligible_since_special += 1
	else:
		_eligible_since_special = 0
	return kind


## Set a moving platform's travel limits from its width and the visible
## span. Shared by _spawn_moving and activate_width_boost (widening
## changes the width, so the limits must be recomputed for it).
func _apply_travel_limits(p: Platform) -> void:
	var half: float = p.width * 0.5
	p.min_center_x = GameConfig.PLAY_MIN_X + half
	p.max_center_x = GameConfig.PLAY_MAX_X - half
	# On portrait the camera zooms in, so clamp the travel to the visible
	# span (with a margin) — the platform must stay on screen while it
	# sweeps, or the player cannot time the drop. In landscape the visible
	# span covers the whole play area and this changes nothing.
	if visible_half_width > 0.0:
		var margin: float = half + GameConfig.PORTRAIT_TRAVEL_MARGIN
		p.min_center_x = maxf(p.min_center_x, GameConfig.WORLD_CENTER_X - visible_half_width + margin)
		p.max_center_x = minf(p.max_center_x, GameConfig.WORLD_CENTER_X + visible_half_width - margin)
		# Safety: if the platform is wider than the visible span, centre it
		# instead of producing an inverted range.
		if p.min_center_x > p.max_center_x:
			p.min_center_x = GameConfig.WORLD_CENTER_X
			p.max_center_x = GameConfig.WORLD_CENTER_X
	p.position.x = clampf(p.position.x, p.min_center_x, p.max_center_x)


## Called by Main when the visible span changes (resize / orientation).
## Updates the active platform's travel limits so it never slides
## off-screen; the platform's own _process reverses it at the new limits.
func apply_visible_range(half_width: float) -> void:
	visible_half_width = half_width
	if active_platform == null or half_width <= 0.0:
		return
	_apply_travel_limits(active_platform)


func _speed_for_height(h: int) -> float:
	return minf(GameConfig.BASE_SPEED + GameConfig.SPEED_PER_LEVEL * float(h), GameConfig.MAX_SPEED)


func _color_for_height(h: int) -> Color:
	var palette: Array[Color] = GameConfig.PLATFORM_COLORS
	return palette[h % palette.size()]


func _spawn_cut_piece(cut_rect: Rect2, col: Color, survivor_center_x: float) -> void:
	var piece := Platform.new()
	piece.setup(cut_rect.size.x, col)
	piece.position = cut_rect.get_center()
	# Pop outward, away from the surviving tower, with a little spin.
	var outward: float = 1.0 if cut_rect.get_center().x >= survivor_center_x else -1.0
	piece.start_falling(
		Vector2(outward * GameConfig.FALL_POP_X, GameConfig.FALL_POP_Y),
		outward * GameConfig.FALL_SPIN
	)
	add_child(piece)


func _handle_miss(moving: Platform) -> void:
	# The whole platform falls away; the round ends.
	moving.start_falling(
		Vector2(float(moving.move_dir) * GameConfig.FALL_POP_X, GameConfig.FALL_POP_Y),
		float(moving.move_dir) * GameConfig.FALL_SPIN
	)
	round_over = true
	game_over.emit(score, height)
