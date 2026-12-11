class_name PowerUpManager
extends RefCounted

## Stage 3 power-up management. Owns the inventory (Slow Motion and
## Width Boost charges), the active Slow Motion timer, and the earn
## rules — height milestones and Perfect-streak thresholds. Pure logic
## with explicit state, so every rule is directly unit-testable
## headlessly (see tests/test_sky_stackers.gd).
##
## Design (brief §6, §12 — numbers in GameConfig, reasons there):
## - Both power-ups are EARNED ONLY (milestones / streaks). No random
##   drops, no purchases, no auto-use anywhere.
## - Inventory is capped at 3 charges each — no stockpiling.
## - A grant that would exceed the cap converts to +250 points instead,
##   so the reward is never silently lost.
## - Milestones (every 10 heights): +250 points + one charge of
##   whichever power-up the player has FEWER of (tie -> Slow Motion).
## - Streak rewards (one-time per run per threshold): streak 5 -> Width
##   Boost, streak 8 -> Slow Motion, streak 12 -> one of each.
## - Slow Motion: 0.5x platform speed for 6 s. Width Boost: +40 px on
##   the active moving platform, capped at the 280 base width.
## - Inventory persists across in-game restarts (restart() in the
##   controller keeps the counts); the grant flags and the slow-mo timer
##   reset with each run. Call reset_run() on restart.

const KIND_SLOW: String = "slow"
const KIND_WIDTH: String = "width"

var slow_mo_count: int = 0
var width_count: int = 0
var slow_mo_time_left: float = 0.0
# Thresholds already granted this run (so a streak of 5 grants once even
# though the streak passes through 5 only once anyway, and a height
# milestone fires once per height). Keys are the height / streak value.
var _milestones_granted: Dictionary = {}
var _streaks_granted: Dictionary = {}


## Slow Motion is currently slowing the platform.
func slow_mo_active() -> bool:
	return slow_mo_time_left > 0.0


## Tick the active Slow Motion timer. Call every frame from the
## controller's _process.
func tick(delta: float) -> void:
	if slow_mo_time_left > 0.0:
		slow_mo_time_left = maxf(0.0, slow_mo_time_left - delta)


## Reset per-run state: grant flags and the active timer. Inventory
## counts are deliberately KEPT (a restart must not wipe earned charges).
func reset_run() -> void:
	_milestones_granted.clear()
	_streaks_granted.clear()
	slow_mo_time_left = 0.0


## Try to spend one Slow Motion charge. Fails (returns false, nothing
## consumed) with no charges, or while Slow Motion is already active.
## On success the 6 s timer starts.
func try_activate_slow_mo() -> bool:
	if slow_mo_count <= 0:
		return false
	if slow_mo_active():
		return false
	slow_mo_count -= 1
	slow_mo_time_left = GameConfig.SLOW_MO_DURATION
	return true


## Try to spend one Width Boost charge. Fails (returns false, nothing
## consumed) with no charges. The caller applies the widening — this
## function only owns the inventory. The caller must ALSO refuse (and
## not consume) when the active platform is already at max width; see
## StackController.activate_width_boost().
func try_spend_width_boost() -> bool:
	if width_count <= 0:
		return false
	width_count -= 1
	return true


## Height-milestone grant. Call with the new tower height after a
## placement; returns a Dictionary {slow_mo, width, points} of what was
## granted (all zeros when this height is not a milestone or was already
## granted this run). Milestones fire at heights 10, 20, 30, ...
func grant_for_milestone(height: int) -> Dictionary:
	var none := {"slow_mo": 0, "width": 0, "points": 0}
	if height <= 0 or height % GameConfig.MILESTONE_EVERY != 0:
		return none
	if _milestones_granted.has(height):
		return none
	_milestones_granted[height] = true
	return _grant_one_charge(GameConfig.MILESTONE_POINTS)


## Perfect-streak grant. Call with the new combo streak after a Perfect;
## returns a Dictionary {slow_mo, width, points} (all zeros when this
## streak is not a reward threshold or was already granted this run).
func grant_for_streak(streak: int) -> Dictionary:
	var none := {"slow_mo": 0, "width": 0, "points": 0}
	var want_slow := false
	var want_width := false
	match streak:
		GameConfig.STREAK_REWARD_WIDTH:
			want_width = true
		GameConfig.STREAK_REWARD_SLOW:
			want_slow = true
		GameConfig.STREAK_REWARD_BOTH:
			want_slow = true
			want_width = true
		_:
			return none
	if _streaks_granted.has(streak):
		return none
	_streaks_granted[streak] = true
	var out := {"slow_mo": 0, "width": 0, "points": 0}
	if want_slow:
		if slow_mo_count < GameConfig.POWERUP_MAX_INVENTORY:
			slow_mo_count += 1
			out["slow_mo"] = 1
		else:
			out["points"] += GameConfig.POWERUP_FULL_POINTS
	if want_width:
		if width_count < GameConfig.POWERUP_MAX_INVENTORY:
			width_count += 1
			out["width"] = 1
		else:
			out["points"] += GameConfig.POWERUP_FULL_POINTS
	return out


## Grant one charge of the power-up the player has fewer of (tie ->
## Slow Motion), plus the milestone points. A charge that would exceed
## the cap converts to +250 points instead.
func _grant_one_charge(points: int) -> Dictionary:
	var out := {"slow_mo": 0, "width": 0, "points": points}
	if slow_mo_count <= width_count:
		if slow_mo_count < GameConfig.POWERUP_MAX_INVENTORY:
			slow_mo_count += 1
			out["slow_mo"] = 1
		else:
			out["points"] += GameConfig.POWERUP_FULL_POINTS
	else:
		if width_count < GameConfig.POWERUP_MAX_INVENTORY:
			width_count += 1
			out["width"] = 1
		else:
			out["points"] += GameConfig.POWERUP_FULL_POINTS
	return out


## Human-readable description of a grant, for the announcement banner.
## e.g. "Slow Motion +1" / "Width Boost +1" / "Slow Motion +1, Width Boost +1".
static func describe_grant(granted: Dictionary) -> String:
	var parts: Array[String] = []
	if int(granted.get("slow_mo", 0)) > 0:
		parts.append("Slow Motion +%d" % int(granted["slow_mo"]))
	if int(granted.get("width", 0)) > 0:
		parts.append("Width Boost +%d" % int(granted["width"]))
	if int(granted.get("points", 0)) > 0:
		parts.append("+%d pts" % int(granted["points"]))
	return ", ".join(parts)
