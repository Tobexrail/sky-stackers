# SKY STACKERS — Stage 3 headless tests (Stage 1 + refinement + combo +
# special mechanics). Run: godot --headless --path . --script res://tests/test_sky_stackers.gd
# Exit code 0 = all pass, 1 = any failure. Follows the
# godot-gdscript-headless-testing skill: the runner counts failures itself
# because Godot's exit code only reflects quit().
extends SceneTree

var passed := 0
var failed := 0

# Stage 3 signal captures (test_controller_specials connects the
# controller's signals to these so the test can assert on what fired).
var _spawned_kinds: Array[int] = []
var _last_milestone_height: int = -1
var _last_milestone_grant: Dictionary = {}
var _last_streak: int = -1
var _last_streak_grant: Dictionary = {}


func _initialize() -> void:
	await run_tests()
	print("SKY-STACKERS TESTS: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
		print("  ok: " + label)
	else:
		failed += 1
		push_error("FAIL: " + label)


func check_eq(actual: Variant, expected: Variant, label: String) -> void:
	check(actual == expected, "%s (expected %s, got %s)" % [label, str(expected), str(actual)])


func run_tests() -> void:
	# Stage 5: the old scene tests drive gameplay through the controller
	# and Main._restart(), which no longer need the tutorial — mark it
	# seen first so no tutorial overlay appears in them. The Stage 5
	# tutorial test manages the flag itself (and restores it).
	SaveManager.save_progress(true)
	test_grades()
	test_combo_tiers()
	test_special_decide()
	test_powerup_manager()
	test_cut_left()
	test_cut_right()
	test_cut_both()
	test_narrow()
	test_miss()
	test_perfect_snap()
	test_touching()
	await test_controller_run()
	await test_controller_specials()
	await test_best_live_update()
	await test_camera_framing()
	await test_travel_gap()
	await test_save_manager()
	test_sky_phase_bands()
	test_sky_palette_separation()
	test_stage4_no_gameplay_changes()
	await test_sky_world_scene()
	await test_sky_camera_long_run()
	test_leaderboard()
	await test_settings()
	await test_tutorial_flow()
	await test_perfect_count()
	await test_stage5_main_flow()
	await test_audio_synthesis()
	await test_audio_volumes()
	await test_audio_cues()
	await test_audio_main_wiring()
	await test_audio_pause()
	await test_dec13_cosmetic_fixes()


# --- StackMath.grade_for_offset boundaries (base width 280: Stage 1 values) ---
func test_grades() -> void:
	check_eq(StackMath.grade_for_offset(0.0, 280.0), StackMath.Grade.PERFECT, "grade offset 0 = PERFECT")
	check_eq(StackMath.grade_for_offset(10.0, 280.0), StackMath.Grade.PERFECT, "grade offset 10 = PERFECT (boundary)")
	check_eq(StackMath.grade_for_offset(10.01, 280.0), StackMath.Grade.GOOD, "grade offset 10.01 = GOOD")
	check_eq(StackMath.grade_for_offset(36.0, 280.0), StackMath.Grade.GOOD, "grade offset 36 = GOOD (boundary)")
	check_eq(StackMath.grade_for_offset(36.01, 280.0), StackMath.Grade.NORMAL, "grade offset 36.01 = NORMAL")
	check_eq(StackMath.grade_for_offset(-8.0, 280.0), StackMath.Grade.PERFECT, "grade offset -8 = PERFECT (negative side)")
	check_eq(StackMath.grade_for_offset(200.0, 280.0), StackMath.Grade.NORMAL, "grade offset 200 = NORMAL")
	# Width-scaled bands (Stage 2): a 20 px base has Perfect 5 px, Good
	# 10 px, so the grades stay meaningful on a narrow tower.
	check_eq(StackMath.grade_for_offset(5.0, 20.0), StackMath.Grade.PERFECT, "grade narrow: offset 5 = PERFECT (5 px band)")
	check_eq(StackMath.grade_for_offset(5.01, 20.0), StackMath.Grade.GOOD, "grade narrow: offset 5.01 = GOOD")
	check_eq(StackMath.grade_for_offset(10.0, 20.0), StackMath.Grade.GOOD, "grade narrow: offset 10 = GOOD (boundary)")
	check_eq(StackMath.grade_for_offset(10.01, 20.0), StackMath.Grade.NORMAL, "grade narrow: offset 10.01 = NORMAL")
	# Mid widths: 100 px base still grades 10/36 (Stage 1 values hold);
	# 60 px base keeps Perfect 10 but Good tightens to 30.
	check_eq(StackMath.grade_for_offset(10.0, 100.0), StackMath.Grade.PERFECT, "grade w100: offset 10 = PERFECT")
	check_eq(StackMath.grade_for_offset(36.0, 100.0), StackMath.Grade.GOOD, "grade w100: offset 36 = GOOD")
	check_eq(StackMath.grade_for_offset(30.0, 60.0), StackMath.Grade.GOOD, "grade w60: offset 30 = GOOD (band 30)")
	check_eq(StackMath.grade_for_offset(30.01, 60.0), StackMath.Grade.NORMAL, "grade w60: offset 30.01 = NORMAL")


# --- Combo multiplier tiers (brief §4, exact) ---
# Streak is counted AFTER the placement that just landed.
func test_combo_tiers() -> void:
	check_eq(StackMath.combo_multiplier_for_streak(0), 1.0, "combo: streak 0 = x1 (no combo)")
	check_eq(StackMath.combo_multiplier_for_streak(1), 1.0, "combo: streak 1 = x1")
	check_eq(StackMath.combo_multiplier_for_streak(2), 1.0, "combo: streak 2 = x1")
	check_eq(StackMath.combo_multiplier_for_streak(3), 1.5, "combo: streak 3 = x1.5 (tier boundary)")
	check_eq(StackMath.combo_multiplier_for_streak(4), 1.5, "combo: streak 4 = x1.5")
	check_eq(StackMath.combo_multiplier_for_streak(5), 2.0, "combo: streak 5 = x2 (tier boundary)")
	check_eq(StackMath.combo_multiplier_for_streak(7), 2.0, "combo: streak 7 = x2")
	check_eq(StackMath.combo_multiplier_for_streak(8), 3.0, "combo: streak 8 = x3 (tier boundary)")
	check_eq(StackMath.combo_multiplier_for_streak(11), 3.0, "combo: streak 11 = x3")
	check_eq(StackMath.combo_multiplier_for_streak(12), 4.0, "combo: streak 12 = x4 (tier boundary)")
	check_eq(StackMath.combo_multiplier_for_streak(20), 4.0, "combo: streak 20 = x4 (capped)")
	# Perfect points at each tier (brief §4 examples).
	check_eq(StackMath.points_for_perfect(1), 250, "combo: 1st Perfect = 250")
	check_eq(StackMath.points_for_perfect(2), 250, "combo: 2nd Perfect = 250")
	check_eq(StackMath.points_for_perfect(3), 375, "combo: 3rd Perfect = 375")
	check_eq(StackMath.points_for_perfect(5), 500, "combo: 5th Perfect = 500")
	check_eq(StackMath.points_for_perfect(8), 750, "combo: 8th Perfect = 750")
	check_eq(StackMath.points_for_perfect(12), 1000, "combo: 12th Perfect = 1000")
	# Good/Normal stay flat and unmultiplied, whatever the streak.
	check_eq(StackMath.points_for_grade(StackMath.Grade.GOOD), 150, "combo: GOOD always 150")
	check_eq(StackMath.points_for_grade(StackMath.Grade.NORMAL), 100, "combo: NORMAL always 100")
	# Multiplier display: whole numbers without ".0".
	check_eq(StackMath.format_multiplier(1.0), "1", "combo: format x1")
	check_eq(StackMath.format_multiplier(1.5), "1.5", "combo: format x1.5")
	check_eq(StackMath.format_multiplier(2.0), "2", "combo: format x2")
	check_eq(StackMath.format_multiplier(4.0), "4", "combo: format x4")


# --- Stage 3: special-platform spawn rules (StackMath.decide_special) ---
# Fairness gates, all pure: never early, never on a narrow tower, never
# back-to-back; the roll bands are Golden < 0.075, Speed 0.075..0.15
# (Speed only from height 8). The pity guarantee lives in the
# controller (needs run state) and is covered by test_controller_specials.
func test_special_decide() -> void:
	var G: int = StackMath.Special.GOLDEN
	var S: int = StackMath.Special.SPEED
	var N: int = StackMath.Special.NONE
	# Never before height 6, whatever the roll.
	check_eq(StackMath.decide_special(0, 280.0, false, 0.01), N, "special: height 0 never special")
	check_eq(StackMath.decide_special(5, 280.0, false, 0.01), N, "special: height 5 never special")
	# Height 6: Golden rolls, Speed not yet eligible.
	check_eq(StackMath.decide_special(6, 280.0, false, 0.01), G, "special: height 6 roll 0.01 = GOLDEN")
	check_eq(StackMath.decide_special(6, 280.0, false, 0.074), G, "special: height 6 roll 0.074 = GOLDEN")
	check_eq(StackMath.decide_special(6, 280.0, false, 0.075), N, "special: height 6 roll 0.075 = NONE (Speed not eligible yet)")
	check_eq(StackMath.decide_special(6, 280.0, false, 0.10), N, "special: height 6 roll 0.10 = NONE")
	check_eq(StackMath.decide_special(6, 280.0, false, 0.50), N, "special: height 6 roll 0.50 = NONE")
	# Height 8+: both bands open.
	check_eq(StackMath.decide_special(8, 280.0, false, 0.05), G, "special: height 8 roll 0.05 = GOLDEN")
	check_eq(StackMath.decide_special(8, 280.0, false, 0.075), S, "special: height 8 roll 0.075 = SPEED (band boundary)")
	check_eq(StackMath.decide_special(8, 280.0, false, 0.10), S, "special: height 8 roll 0.10 = SPEED")
	check_eq(StackMath.decide_special(8, 280.0, false, 0.149), S, "special: height 8 roll 0.149 = SPEED")
	check_eq(StackMath.decide_special(8, 280.0, false, 0.15), N, "special: height 8 roll 0.15 = NONE (band boundary)")
	check_eq(StackMath.decide_special(20, 280.0, false, 0.90), N, "special: height 20 roll 0.90 = NONE")
	# Never on a critically narrow tower, whatever the roll or height.
	check_eq(StackMath.decide_special(10, 59.0, false, 0.01), N, "special: width 59 never special")
	check_eq(StackMath.decide_special(10, 60.0, false, 0.01), G, "special: width 60 is eligible (boundary)")
	# Never back-to-back with a special.
	check_eq(StackMath.decide_special(10, 280.0, true, 0.01), N, "special: never two in a row (last was special)")
	# Flat bonuses, never multiplied by the combo (the combo applies to
	# the Perfect points only; the bonus is added on top afterwards).
	check_eq(StackMath.special_bonus(G), 500, "special: Golden bonus is +500")
	check_eq(StackMath.special_bonus(S), 200, "special: Speed bonus is +200")
	check_eq(StackMath.special_bonus(N), 0, "special: ordinary platform bonus is 0")


# --- Stage 3: PowerUpManager — inventory, activation, earn rules ---
# Every rule is exercised directly here; the controller test below
# covers the same rules end-to-end through real placements.
func test_powerup_manager() -> void:
	var pm := PowerUpManager.new()
	check_eq(pm.slow_mo_count, 0, "powerups: Slow Motion starts at 0")
	check_eq(pm.width_count, 0, "powerups: Width Boost starts at 0")
	check_eq(pm.slow_mo_active(), false, "powerups: Slow Motion starts inactive")
	check_eq(pm.try_activate_slow_mo(), false, "powerups: Slow Motion with 0 charges refuses")
	check_eq(pm.try_spend_width_boost(), false, "powerups: Width Boost with 0 charges refuses")

	# Milestones fire only at heights 10, 20, 30... and only once per run.
	var none9: Dictionary = pm.grant_for_milestone(9)
	check_eq(int(none9["points"]), 0, "powerups: height 9 is not a milestone")
	var m10: Dictionary = pm.grant_for_milestone(10)
	check_eq(int(m10["points"]), 250, "powerups: height-10 milestone pays +250 points")
	check_eq(int(m10["slow_mo"]), 1, "powerups: height-10 milestone grants Slow Motion +1 (tie 0/0 -> Slow Motion)")
	check_eq(int(m10["width"]), 0, "powerups: height-10 milestone grants no Width Boost")
	check_eq(pm.slow_mo_count, 1, "powerups: Slow Motion count 1 after the milestone")
	var m10_again: Dictionary = pm.grant_for_milestone(10)
	check_eq(int(m10_again["points"]), 0, "powerups: height-10 milestone does not fire twice in one run")
	# Height 20: Slow Motion (1) has more than Width Boost (0), so the
	# charge goes to Width Boost — the inventory stays balanced.
	var m20: Dictionary = pm.grant_for_milestone(20)
	check_eq(int(m20["width"]), 1, "powerups: height-20 milestone grants the power-up with fewer charges (Width Boost)")
	check_eq(int(m20["points"]), 250, "powerups: height-20 milestone still pays +250 points")

	# Streak rewards: 5 -> Width Boost, 8 -> Slow Motion, 12 -> both.
	# Non-threshold streaks grant nothing.
	check_eq(int(pm.grant_for_streak(4)["width"]), 0, "powerups: streak 4 grants nothing")
	var s5: Dictionary = pm.grant_for_streak(5)
	check_eq(int(s5["width"]), 1, "powerups: streak 5 grants Width Boost +1")
	check_eq(int(s5["slow_mo"]), 0, "powerups: streak 5 grants no Slow Motion")
	check_eq(int(pm.grant_for_streak(5)["width"]), 0, "powerups: streak 5 does not grant twice in one run")
	var s8: Dictionary = pm.grant_for_streak(8)
	check_eq(int(s8["slow_mo"]), 1, "powerups: streak 8 grants Slow Motion +1")
	var s12: Dictionary = pm.grant_for_streak(12)
	check_eq(int(s12["slow_mo"]), 1, "powerups: streak 12 grants Slow Motion +1")
	check_eq(int(s12["width"]), 1, "powerups: streak 12 grants Width Boost +1")
	check_eq(int(s12["points"]), 0, "powerups: streak 12 grants no points when both inventories have room")

	# Cap: a grant at the 3-charge cap converts to +250 points instead
	# of being silently lost. Fill Slow Motion to 3, then grant streak 8
	# on a fresh manager state — use a new manager for a clean cap test.
	var pm2 := PowerUpManager.new()
	pm2.slow_mo_count = 3
	pm2.width_count = 3
	var cap8: Dictionary = pm2.grant_for_streak(8)
	check_eq(int(cap8["slow_mo"]), 0, "powerups: streak 8 at the cap grants no charge")
	check_eq(int(cap8["points"]), 250, "powerups: streak 8 at the cap converts to +250 points")
	var cap12: Dictionary = pm2.grant_for_streak(12)
	check_eq(int(cap12["points"]), 500, "powerups: streak 12 at both caps converts to +500 points")
	var capm: Dictionary = pm2.grant_for_milestone(10)
	check_eq(int(capm["points"]), 500, "powerups: milestone at both caps pays +250 base + 250 conversion = 500")

	# Activation: spends one charge, starts the 6 s timer at 0.5x; a
	# second activation while active is refused and spends nothing.
	var pm3 := PowerUpManager.new()
	pm3.slow_mo_count = 2
	check_eq(pm3.try_activate_slow_mo(), true, "powerups: Slow Motion activates with charges")
	check_eq(pm3.slow_mo_count, 1, "powerups: Slow Motion spends exactly one charge")
	check_eq(pm3.slow_mo_active(), true, "powerups: Slow Motion is active after activation")
	check_eq(pm3.slow_mo_time_left, 6.0, "powerups: Slow Motion lasts 6.0 s")
	check_eq(pm3.try_activate_slow_mo(), false, "powerups: Slow Motion refuses while already active")
	check_eq(pm3.slow_mo_count, 1, "powerups: refused activation spends no charge")
	pm3.tick(3.0)
	check_eq(pm3.slow_mo_active(), true, "powerups: Slow Motion still active after 3 s")
	check_eq(pm3.slow_mo_time_left, 3.0, "powerups: Slow Motion has 3.0 s left after 3 s")
	pm3.tick(3.0)
	check_eq(pm3.slow_mo_active(), false, "powerups: Slow Motion expires after 6 s")
	check_eq(pm3.try_activate_slow_mo(), true, "powerups: Slow Motion can activate again after expiry")
	check_eq(pm3.slow_mo_count, 0, "powerups: second activation spends the last charge")
	check_eq(pm3.try_activate_slow_mo(), false, "powerups: Slow Motion with 0 charges refuses again")
	# Width Boost spending.
	pm3.width_count = 1
	check_eq(pm3.try_spend_width_boost(), true, "powerups: Width Boost spends with charges")
	check_eq(pm3.width_count, 0, "powerups: Width Boost count 0 after spending")

	# reset_run (restart): inventory is KEPT, grant flags and the timer
	# reset — so a restart never wipes earned charges but the same
	# milestone/streak can be earned again in the new run. Earn some
	# grants first (so the flags are set), then pin the inventory to
	# known values before the reset check.
	var pm4 := PowerUpManager.new()
	pm4.grant_for_milestone(10)
	pm4.grant_for_streak(5)
	pm4.slow_mo_count = 2
	pm4.width_count = 1
	pm4.try_activate_slow_mo()
	check_eq(pm4.slow_mo_active(), true, "powerups: Slow Motion active before reset")
	pm4.reset_run()
	check_eq(pm4.slow_mo_count, 1, "powerups: reset keeps the Slow Motion inventory (2 - 1 spent)")
	check_eq(pm4.width_count, 1, "powerups: reset keeps the Width Boost inventory")
	check_eq(pm4.slow_mo_active(), false, "powerups: reset clears the Slow Motion timer")
	var m10_after: Dictionary = pm4.grant_for_milestone(10)
	check_eq(int(m10_after["points"]), 250, "powerups: milestone 10 can be earned again after reset")

	# Grant descriptions (used verbatim in the announcement banner).
	check_eq(PowerUpManager.describe_grant({"slow_mo": 1, "width": 0, "points": 250}), "Slow Motion +1, +250 pts", "powerups: grant description (Slow Motion + points)")
	check_eq(PowerUpManager.describe_grant({"slow_mo": 1, "width": 1, "points": 0}), "Slow Motion +1, Width Boost +1", "powerups: grant description (both charges)")
	check_eq(PowerUpManager.describe_grant({"slow_mo": 0, "width": 0, "points": 500}), "+500 pts", "powerups: grant description (points only)")


# --- Left-side overhang: moving platform left of base, excess cut on the left ---
# Landed y: the survivor sits FLUSH on the base (survivor bottom == base
# top edge, -54), NOT at the moving platform's travel y (-100). The travel
# height is a spawn matter only; the final placement position comes from
# the platform below + the platform thickness.
func test_cut_left() -> void:
	var base := Rect2(500.0, -54.0, 280.0, 36.0)  # centre x 640
	var moving := Rect2(460.0, -100.0, 200.0, 36.0)  # centre x 560, offset -80
	var r: Dictionary = StackMath.compute_placement(moving, base)
	check_eq(bool(r["missed"]), false, "cut-left: not missed")
	check_eq(int(r["grade"]), StackMath.Grade.NORMAL, "cut-left: grade NORMAL (offset 80)")
	var survivor: Rect2 = r["survivor"]
	check_eq(survivor.position.x, 500.0, "cut-left: survivor starts at base left edge")
	check_eq(survivor.size.x, 160.0, "cut-left: survivor width 160")
	check_eq(survivor.position.y, -90.0, "cut-left: survivor lands flush (bottom on base top edge)")
	check_eq(survivor.end.y, base.position.y, "cut-left: survivor touches the base (gap 0)")
	var cuts: Array = r["cuts"]
	check_eq(cuts.size(), 1, "cut-left: exactly one cut piece")
	var cut: Rect2 = cuts[0]
	check_eq(cut.position.x, 460.0, "cut-left: cut starts at moving left edge")
	check_eq(cut.size.x, 40.0, "cut-left: cut width 40")
	check_eq(cut.position.y, -90.0, "cut-left: cut starts at the landed y")


# --- Right-side overhang: mirror of the left case ---
func test_cut_right() -> void:
	var base := Rect2(500.0, -54.0, 280.0, 36.0)
	var moving := Rect2(620.0, -100.0, 200.0, 36.0)  # centre x 720, offset +80
	var r: Dictionary = StackMath.compute_placement(moving, base)
	check_eq(bool(r["missed"]), false, "cut-right: not missed")
	check_eq(int(r["grade"]), StackMath.Grade.NORMAL, "cut-right: grade NORMAL")
	var survivor: Rect2 = r["survivor"]
	check_eq(survivor.position.x, 620.0, "cut-right: survivor starts at moving left edge")
	check_eq(survivor.size.x, 160.0, "cut-right: survivor width 160")
	check_eq(survivor.position.y, -90.0, "cut-right: survivor lands flush")
	check_eq(survivor.end.y, base.position.y, "cut-right: survivor touches the base (gap 0)")
	var cuts: Array = r["cuts"]
	check_eq(cuts.size(), 1, "cut-right: exactly one cut piece")
	var cut: Rect2 = cuts[0]
	check_eq(cut.position.x, 780.0, "cut-right: cut starts at base right edge")
	check_eq(cut.size.x, 40.0, "cut-right: cut width 40")
	check_eq(cut.position.y, -90.0, "cut-right: cut starts at the landed y")


# --- Both-side overhang: moving platform wider than the base ---
# Offset +11 puts it just outside PERFECT (so the overlap path runs,
# not the perfect snap), while the moving platform still overhangs both
# sides of the narrower base.
func test_cut_both() -> void:
	var base := Rect2(500.0, -54.0, 200.0, 36.0)  # centre x 600, width 200
	var moving := Rect2(461.0, -100.0, 300.0, 36.0)  # centre x 611, width 300
	var r: Dictionary = StackMath.compute_placement(moving, base)
	check_eq(bool(r["missed"]), false, "cut-both: not missed")
	check_eq(int(r["grade"]), StackMath.Grade.GOOD, "cut-both: grade GOOD (offset 11)")
	var survivor: Rect2 = r["survivor"]
	check_eq(survivor, Rect2(500.0, -90.0, 200.0, 36.0), "cut-both: survivor is the overlap interval, landed flush")
	check_eq(survivor.end.y, base.position.y, "cut-both: survivor touches the base (gap 0)")
	var cuts: Array = r["cuts"]
	check_eq(cuts.size(), 2, "cut-both: two cut pieces")
	var left_cut: Rect2 = cuts[0]
	var right_cut: Rect2 = cuts[1]
	check_eq(left_cut, Rect2(461.0, -90.0, 39.0, 36.0), "cut-both: left cut rect")
	check_eq(right_cut, Rect2(700.0, -90.0, 61.0, 36.0), "cut-both: right cut rect")


# --- Very narrow remaining platform ---
# Stage 2: with width-scaled tolerances, a 20 px-wide platform grades
# Perfect 5 px / Good 10 px, so offset 15 is NORMAL again (in Stage 1
# the absolute 36 px GOOD band made it GOOD — every surviving placement
# on a narrow platform graded GOOD or PERFECT).
func test_narrow() -> void:
	var base := Rect2(630.0, -54.0, 20.0, 36.0)  # centre x 640, width 20
	var moving := Rect2(645.0, -100.0, 20.0, 36.0)  # centre x 655, offset 15
	var r: Dictionary = StackMath.compute_placement(moving, base)
	check_eq(bool(r["missed"]), false, "narrow: not missed")
	check_eq(int(r["grade"]), StackMath.Grade.NORMAL, "narrow: grade NORMAL (offset 15 outside the 10 px Good band)")
	var survivor: Rect2 = r["survivor"]
	check_eq(survivor.size.x, 5.0, "narrow: survivor width 5")
	check_eq(survivor.position.x, 645.0, "narrow: survivor starts at moving left edge")
	check_eq(survivor.end.y, base.position.y, "narrow: survivor touches the base (gap 0)")


# --- Complete miss: no overlap at all ---
func test_miss() -> void:
	var base := Rect2(500.0, -54.0, 280.0, 36.0)
	var moving := Rect2(950.0, -100.0, 100.0, 36.0)  # far right, no overlap
	var r: Dictionary = StackMath.compute_placement(moving, base)
	check_eq(bool(r["missed"]), true, "miss: missed=true")
	check_eq(int(r["grade"]), StackMath.Grade.MISS, "miss: grade MISS")
	# Edge-touching (overlap exactly 0) is also a miss.
	var touching := Rect2(780.0, -100.0, 100.0, 36.0)
	var r2: Dictionary = StackMath.compute_placement(touching, base)
	check_eq(bool(r2["missed"]), true, "miss: edge-touching (0 overlap) is a miss")


# --- Perfect snap: full width kept, centred on the base, nothing cut ---
func test_perfect_snap() -> void:
	var base := Rect2(500.0, -54.0, 280.0, 36.0)  # centre x 640
	var moving := Rect2(545.0, -100.0, 200.0, 36.0)  # centre x 645, offset 5
	var r: Dictionary = StackMath.compute_placement(moving, base)
	check_eq(int(r["grade"]), StackMath.Grade.PERFECT, "perfect: grade PERFECT")
	var survivor: Rect2 = r["survivor"]
	check_eq(survivor.size.x, 200.0, "perfect: survivor keeps full width 200")
	check_eq(survivor.get_center().x, 640.0, "perfect: survivor centred on base")
	check_eq(survivor.end.y, base.position.y, "perfect: survivor touches the base (gap 0)")
	var cuts: Array = r["cuts"]
	check_eq(cuts.size(), 0, "perfect: nothing cut")


# --- Touching: every grade lands flush on the platform below ---
# The refinement's core rule — survivor bottom edge == base top edge,
# whatever the grade, the offset, or the travel height the platform came
# from. A travel height of -400 (far above the tower) must not leak into
# the placement position.
func test_touching() -> void:
	var cases: Array = [
		[Rect2(500.0, -54.0, 280.0, 36.0), Rect2(545.0, -400.0, 200.0, 36.0), "touching: PERFECT from far travel height"],
		[Rect2(500.0, -54.0, 280.0, 36.0), Rect2(470.0, -400.0, 200.0, 36.0), "touching: GOOD left overhang"],
		[Rect2(500.0, -54.0, 280.0, 36.0), Rect2(610.0, -400.0, 200.0, 36.0), "touching: GOOD right overhang"],
		[Rect2(500.0, -54.0, 280.0, 36.0), Rect2(460.0, -400.0, 200.0, 36.0), "touching: NORMAL left overhang"],
		[Rect2(500.0, -54.0, 200.0, 36.0), Rect2(461.0, -400.0, 300.0, 36.0), "touching: both-side overhang"],
	]
	for c in cases:
		var base: Rect2 = c[0]
		var moving: Rect2 = c[1]
		var r: Dictionary = StackMath.compute_placement(moving, base)
		check_eq(bool(r["missed"]), false, String(c[2]) + " — not missed")
		var survivor: Rect2 = r["survivor"]
		check_eq(survivor.end.y, base.position.y, String(c[2]) + " — gap 0")
		check_eq(survivor.size.y, 36.0, String(c[2]) + " — uniform platform height")


# --- Full controller run: 10 perfects, a GOOD, a NORMAL, a miss, restart ---
func test_controller_run() -> bool:
	var main_scene: PackedScene = load("res://main.tscn")
	var main: Node2D = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var controller: StackController = main.get_node("World/StackController")
	check(controller != null, "controller: Main scene has a StackController")
	# Stage 3 baseline: specials OFF for this run, so the expected scores
	# are deterministic. With specials on, a random Golden/Speed spawn at
	# height >= 6 would add +500/+200 and break the exact totals; the
	# special behaviours themselves are covered by test_controller_specials.
	# Milestones and streak rewards still fire (they are not specials).
	controller.specials_enabled = false
	check_eq(controller.height, 0, "controller: height starts 0")
	check_eq(controller.score, 0, "controller: score starts 0")
	check(controller.active_platform != null, "controller: a moving platform is active at start")

	# 10 perfect placements, driven through the real drop path. After every
	# one, the new top must physically touch the platform below it (gap 0).
	for i in range(10):
		var prev_top: Platform = controller.top_platform
		_place_at(controller, controller.top_platform.position.x)
		var res: Dictionary = controller.drop_active_platform()
		check_eq(bool(res["dropped"]), true, "controller: perfect drop %d lands" % (i + 1))
		var gap: float = prev_top.rect().position.y - controller.top_platform.rect().end.y
		check(absf(gap) < 0.01, "controller: drop %d touches the platform below (gap %.2f)" % [i + 1, gap])
	check_eq(controller.height, 10, "controller: height 10 after 10 perfects")
	# Stage 2 combo math: 250+250+375+375+500+500+500+750+750+750 = 5000,
	# plus the Stage 3 height-10 milestone (+250 points).
	check_eq(controller.score, 5250, "controller: score 5250 (10 perfects with combo multipliers + height-10 milestone +250)")
	check_eq(controller.combo_streak, 10, "controller: combo streak 10 after 10 perfects")
	check_eq(controller.best_combo, 10, "controller: best combo 10 after 10 perfects")
	check_eq(controller.combo_multiplier(), 3.0, "controller: multiplier x3 at streak 10")
	check_eq(controller.top_platform.width, 280.0, "controller: perfects preserve full width 280")
	# Stage 3 earn rules fired on the way up: streak 5 -> Width Boost +1,
	# streak 8 -> Slow Motion +1, height-10 milestone -> Slow Motion +1
	# (tie 0/0 goes to Slow Motion). No points beyond the milestone +250.
	check_eq(controller.powerups.slow_mo_count, 2, "controller: Slow Motion x2 earned (streak 8 + height-10 milestone)")
	check_eq(controller.powerups.width_count, 1, "controller: Width Boost x1 earned (streak 5)")
	# The tower rose exactly one platform height per level (36 px), not the
	# old 186 px travel-height step: 10 levels = 360 px above the base.
	check_eq(controller.top_platform.position.y, -378.0, "controller: tower top 360 px above base after 10 levels")

	# GOOD placement: offset +30 (within the 36 px GOOD band).
	var prev_good: Platform = controller.top_platform
	_place_at(controller, controller.top_platform.position.x + 30.0)
	var good_res: Dictionary = controller.drop_active_platform()
	check_eq(int(good_res["grade"]), StackMath.Grade.GOOD, "controller: offset 30 grades GOOD")
	check_eq(controller.score, 5400, "controller: score 5400 after GOOD (+150, flat — no multiplier)")
	check_eq(controller.combo_streak, 0, "controller: GOOD resets the combo streak to 0")
	check_eq(controller.best_combo, 10, "controller: best combo stays 10 after the reset")
	check_eq(controller.top_platform.width, 250.0, "controller: width cut 280 -> 250")
	var gap_good: float = prev_good.rect().position.y - controller.top_platform.rect().end.y
	check(absf(gap_good) < 0.01, "controller: GOOD drop touches the platform below (gap %.2f)" % gap_good)
	# A cut fragment must exist and be falling (visual only, no collision),
	# starting at the landed y — it detaches from the placed platform.
	var falling := 0
	var cut_at_landed_y := false
	for child in controller.get_children():
		if child is Platform and (child as Platform).state == Platform.State.FALLING:
			falling += 1
			if absf((child as Platform).position.y - controller.top_platform.position.y) < 1.0:
				cut_at_landed_y = true
	check(falling >= 1, "controller: GOOD drop spawns a falling cut piece")
	check(cut_at_landed_y, "controller: cut piece starts at the landed platform height")

	# NORMAL placement: offset +100.
	var prev_norm: Platform = controller.top_platform
	_place_at(controller, controller.top_platform.position.x + 100.0)
	var norm_res: Dictionary = controller.drop_active_platform()
	check_eq(int(norm_res["grade"]), StackMath.Grade.NORMAL, "controller: offset 100 grades NORMAL")
	check_eq(controller.score, 5500, "controller: score 5500 after NORMAL (+100, flat)")
	check_eq(controller.combo_streak, 0, "controller: NORMAL keeps the combo reset at 0")
	check_eq(controller.top_platform.width, 150.0, "controller: width cut 250 -> 150")
	var gap_norm: float = prev_norm.rect().position.y - controller.top_platform.rect().end.y
	check(absf(gap_norm) < 0.01, "controller: NORMAL drop touches the platform below (gap %.2f)" % gap_norm)

	# The slower fall (gravity 650) must still be VISIBLE 1.2 s after the
	# cut — at the old gravity 1500 the pieces were already past the kill
	# line by then. Then they must be freed once they drop away (~2.6 s).
	await create_timer(1.2).timeout
	var mid_fall := 0
	for child in controller.get_children():
		if child is Platform and (child as Platform).state == Platform.State.FALLING:
			mid_fall += 1
	check(mid_fall >= 1, "controller: cut pieces still falling 1.2 s after the cut (visible fall)")
	await create_timer(1.4).timeout
	var still_falling := 0
	for child in controller.get_children():
		if child is Platform and (child as Platform).state == Platform.State.FALLING:
			still_falling += 1
	check_eq(still_falling, 0, "controller: falling pieces are freed after dropping away")

	# Complete miss ends the run.
	_place_at(controller, controller.top_platform.position.x + 2000.0)
	var miss_res: Dictionary = controller.drop_active_platform()
	check_eq(int(miss_res["grade"]), StackMath.Grade.MISS, "controller: far drop grades MISS")
	check_eq(controller.round_over, true, "controller: round_over after a miss")
	check_eq(main.state, 1, "controller: Main state is GAME_OVER after a miss")
	# A drop after game over is a no-op.
	var after: Dictionary = controller.drop_active_platform()
	check_eq(bool(after["dropped"]), false, "controller: drop after game over is ignored")

	# Rapid consecutive drops through Main's guarded input path: the second
	# call lands inside the 150 ms debounce and must be ignored.
	main._restart()
	await process_frame
	check_eq(controller.height, 0, "restart: height reset to 0")
	check_eq(controller.score, 0, "restart: score reset to 0")
	check_eq(controller.combo_streak, 0, "restart: combo streak reset to 0")
	check_eq(controller.best_combo, 0, "restart: best combo reset to 0")
	check_eq(controller.top_platform.width, 280.0, "restart: base width restored to 280")
	check_eq(controller.round_over, false, "restart: round_over cleared")
	check_eq(main.state, 0, "restart: Main state back to PLAYING")
	# Stage 3: the earned inventory survives the restart (slow 2, width 1
	# from the first run); only the per-run grant flags and timer reset.
	check_eq(controller.powerups.slow_mo_count, 2, "restart: Slow Motion inventory persists across restart")
	check_eq(controller.powerups.width_count, 1, "restart: Width Boost inventory persists across restart")
	check_eq(controller.powerups.slow_mo_active(), false, "restart: no Slow Motion active after restart")
	_place_at(controller, controller.top_platform.position.x)
	main._try_drop()
	var h1: int = controller.height
	main._try_drop()  # same instant: debounce must swallow this one
	check_eq(controller.height, h1, "debounce: second instant drop is ignored")
	check_eq(h1, 1, "debounce: exactly one placement from the double call")
	# That single placement was a centred drop, so it is a Perfect:
	# streak 1, score 250. Build the combo back up and break it again.
	check_eq(controller.combo_streak, 1, "combo rebuild: streak 1 after the debounce drop")
	check_eq(controller.score, 250, "combo rebuild: score 250 after the debounce drop")
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(controller.combo_streak, 3, "combo rebuild: streak 3 after two more perfects")
	check_eq(controller.best_combo, 3, "combo rebuild: best combo 3")
	check_eq(controller.score, 875, "combo rebuild: score 875 (250+250+375)")
	_place_at(controller, controller.top_platform.position.x + 30.0)
	var rebuild_good: Dictionary = controller.drop_active_platform()
	check_eq(int(rebuild_good["grade"]), StackMath.Grade.GOOD, "combo rebuild: offset 30 grades GOOD")
	check_eq(controller.score, 1025, "combo rebuild: score 1025 after GOOD (+150, flat)")
	check_eq(controller.combo_streak, 0, "combo rebuild: GOOD resets the streak to 0")
	check_eq(controller.best_combo, 3, "combo rebuild: best combo stays 3 after the reset")

	main.queue_free()
	return true


# --- Stage 3: special mechanics end-to-end through real placements ---
# One scripted run that exercises every mechanic live: a Golden spawn
# (forced by the pity rule, deterministic — the raw roll would flake),
# its flat bonus and combo interaction, a Speed spawn and its 1.6x
# factor, a Golden GOOD, the height-10 milestone, Slow Motion and Width
# Boost activation (including their refusal cases), the HUD buttons
# never dropping, and inventory persistence across restart.
# Score trace (Perfect points per streak, then bonuses):
#   5 perfects: 250+250+375+375+500 = 1750 (streak 5 -> Width Boost +1)
#   6th perfect: +500 = 2250; spawn is a pity GOLDEN (height < 8)
#   Golden Perfect (streak 7, x2): 500 + 500 = 1000 -> 3250
#   8th perfect (streak 8, x3): +750 = 4000 (streak 8 -> Slow Motion +1)
#   pity SPEED Perfect (streak 9, x3): 750 + 200 = 950 -> 4950
#   GOOD +150, then height-10 milestone +250 -> 5350 (Slow Motion +1, tie)
#   Golden GOOD: 150 + 500 = 650 -> 6000
func test_controller_specials() -> bool:
	_spawned_kinds.clear()
	_last_milestone_height = -1
	_last_milestone_grant = {}
	_last_streak = -1
	_last_streak_grant = {}
	var main_scene: PackedScene = load("res://main.tscn")
	var main: Node2D = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var controller: StackController = main.get_node("World/StackController")
	var hud: Hud = main.get_node("HUD")
	# Stage 5: Main boots to the menu now, and the HUD button handlers
	# only act while PLAYING — start the run first (tutorial already
	# marked seen above, so this is just the state change).
	main.start_game(false)
	controller.special_spawned.connect(func(kind: int) -> void: _spawned_kinds.append(kind))
	controller.milestone_reached.connect(func(h: int, g: Dictionary) -> void: _last_milestone_height = h; _last_milestone_grant = g)
	controller.streak_reward.connect(func(s: int, g: Dictionary) -> void: _last_streak = s; _last_streak_grant = g)
	# Specials ON (the default) — the pity rule makes the spawns below
	# deterministic; the raw roll is never relied on.
	check_eq(controller.specials_enabled, true, "specials: specials are enabled by default")

	# 5 perfects: no special can spawn before height 6, so this is exact.
	for i in range(5):
		_place_at(controller, controller.top_platform.position.x)
		controller.drop_active_platform()
	check_eq(controller.score, 1750, "specials: score 1750 after 5 perfects")
	check_eq(_last_streak, 5, "specials: streak-5 reward fired")
	check_eq(int(_last_streak_grant["width"]), 1, "specials: streak 5 grants Width Boost +1")
	check_eq(controller.powerups.width_count, 1, "specials: Width Boost inventory 1 after streak 5")

	# Force the pity: 10 eligible spawns without a special (the counter is
	# test-only state — the game itself reaches it by playing). The next
	# spawn must be a Golden (height 6 < 8, so Speed is never forced).
	controller._eligible_since_special = 10
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(controller.score, 2250, "specials: score 2250 after 6th perfect")
	check_eq(controller.active_platform.kind, StackMath.Special.GOLDEN, "specials: pity spawn is GOLDEN at height 6")
	check_eq(controller.active_platform.color, GameConfig.GOLDEN_COLOR, "specials: Golden platform is gold")
	check_eq(_spawned_kinds, [StackMath.Special.GOLDEN], "specials: special_spawned signal fired for the Golden")

	# Golden Perfect at streak 7 (x2): 500 Perfect points + 500 flat
	# bonus = 1000. The bonus is NOT multiplied (1000, not 500 x 2 + ... —
	# the combo applies to the Perfect points only).
	_place_at(controller, controller.top_platform.position.x)
	var golden_res: Dictionary = controller.drop_active_platform()
	check_eq(int(golden_res["grade"]), StackMath.Grade.PERFECT, "specials: centred Golden drop grades PERFECT")
	check_eq(int(golden_res["points"]), 1000, "specials: Golden Perfect pays 500 + 500 bonus = 1000")
	check_eq(int(golden_res["bonus"]), 500, "specials: Golden bonus is 500")
	check_eq(controller.score, 3250, "specials: score 3250 after the Golden Perfect")
	check_eq(controller.last_placed_special, StackMath.Special.GOLDEN, "specials: last placed special is GOLDEN")
	check_eq(controller.last_placed_bonus, 500, "specials: last placed bonus is 500")
	# Never two specials in a row: the next spawn is ordinary even
	# though the pity counter was just reset by the Golden.
	check_eq(controller.active_platform.kind, StackMath.Special.NONE, "specials: no special immediately after a Golden")

	# 8th perfect (streak 8, x3): +750. The spawn after it is the second
	# pity — alternation now gives SPEED (Golden first, then Speed).
	controller._eligible_since_special = 10
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(controller.score, 4000, "specials: score 4000 after 8th perfect")
	check_eq(_last_streak, 8, "specials: streak-8 reward fired")
	check_eq(int(_last_streak_grant["slow_mo"]), 1, "specials: streak 8 grants Slow Motion +1")
	check_eq(controller.powerups.slow_mo_count, 1, "specials: Slow Motion inventory 1 after streak 8")
	check_eq(controller.active_platform.kind, StackMath.Special.SPEED, "specials: second pity spawn is SPEED (alternating)")
	check_eq(controller.active_platform.color, GameConfig.SPEED_COLOR, "specials: Speed platform is orange-red")
	check_eq(_spawned_kinds, [StackMath.Special.GOLDEN, StackMath.Special.SPEED], "specials: special_spawned fired for both specials")
	await process_frame
	check(absf(controller.active_platform.speed_factor - GameConfig.SPEED_PLATFORM_FACTOR) < 0.01, "specials: Speed platform runs at 1.6x (speed_factor %.2f)" % controller.active_platform.speed_factor)

	# Speed Perfect at streak 9 (x3): 750 + 200 = 950.
	_place_at(controller, controller.top_platform.position.x)
	var speed_res: Dictionary = controller.drop_active_platform()
	check_eq(int(speed_res["grade"]), StackMath.Grade.PERFECT, "specials: centred Speed drop grades PERFECT")
	check_eq(int(speed_res["points"]), 950, "specials: Speed Perfect pays 750 + 200 bonus = 950")
	check_eq(int(speed_res["bonus"]), 200, "specials: Speed bonus is 200")
	check_eq(controller.score, 4950, "specials: score 4950 after the Speed Perfect")
	check_eq(controller.active_platform.kind, StackMath.Special.NONE, "specials: no special immediately after a Speed")

	# GOOD (+150), then the height-10 milestone (+250, Slow Motion +1 on
	# the 1/1 tie). The spawn after it is the third pity -> GOLDEN again.
	controller._eligible_since_special = 10
	_place_at(controller, controller.top_platform.position.x + 30.0)
	var good_res: Dictionary = controller.drop_active_platform()
	check_eq(int(good_res["grade"]), StackMath.Grade.GOOD, "specials: offset 30 grades GOOD")
	check_eq(controller.score, 5350, "specials: score 5350 after GOOD + height-10 milestone (+150 + 250)")
	check_eq(_last_milestone_height, 10, "specials: milestone fired at height 10")
	check_eq(int(_last_milestone_grant["points"]), 250, "specials: milestone pays +250 points")
	check_eq(int(_last_milestone_grant["slow_mo"]), 1, "specials: milestone grants Slow Motion +1 on the tie")
	check_eq(controller.powerups.slow_mo_count, 2, "specials: Slow Motion inventory 2 (streak 8 + milestone)")
	check_eq(controller.active_platform.kind, StackMath.Special.GOLDEN, "specials: third pity spawn is GOLDEN again (alternating)")

	# Golden GOOD: 150 flat + 500 bonus = 650, and the combo still resets.
	_place_at(controller, controller.top_platform.position.x + 30.0)
	var golden_good: Dictionary = controller.drop_active_platform()
	check_eq(int(golden_good["grade"]), StackMath.Grade.GOOD, "specials: offset 30 on a Golden grades GOOD")
	check_eq(int(golden_good["points"]), 650, "specials: Golden GOOD pays 150 + 500 bonus = 650")
	check_eq(int(golden_good["bonus"]), 500, "specials: Golden GOOD bonus is still 500")
	check_eq(controller.combo_streak, 0, "specials: Golden GOOD still resets the combo")
	check_eq(controller.score, 6000, "specials: score 6000 after the Golden GOOD")

	# Slow Motion: spends one charge, halves the active platform's speed
	# factor (ordinary platform: 1.0 -> 0.5), refuses while active, and
	# expires after 6 s. A second activation after expiry spends again.
	check_eq(controller.activate_slow_mo(), true, "specials: Slow Motion activates with charges")
	check_eq(controller.powerups.slow_mo_count, 1, "specials: Slow Motion spends one charge")
	check_eq(controller.powerups.slow_mo_active(), true, "specials: Slow Motion is active")
	await process_frame
	check(absf(controller.active_platform.speed_factor - GameConfig.SLOW_MO_FACTOR) < 0.01, "specials: active platform runs at 0.5x under Slow Motion (%.2f)" % controller.active_platform.speed_factor)
	check_eq(controller.activate_slow_mo(), false, "specials: Slow Motion refuses while already active")
	check_eq(controller.powerups.slow_mo_count, 1, "specials: refused Slow Motion spends no charge")
	controller.powerups.tick(6.0)
	check_eq(controller.powerups.slow_mo_active(), false, "specials: Slow Motion expires after 6 s")
	check_eq(controller.activate_slow_mo(), true, "specials: Slow Motion activates again after expiry")
	check_eq(controller.powerups.slow_mo_count, 0, "specials: second activation spends the last charge")
	check_eq(controller.activate_slow_mo(), false, "specials: Slow Motion with 0 charges refuses")
	controller.powerups.tick(6.0)

	# Width Boost: widens the active moving platform by 40, capped at the
	# 280 base width. The tower is 220 wide after the two GOODs (280 ->
	# 250 -> 220), so the mover is 220: 220 + 40 = 260, a second charge
	# 260 + 40 = 300 caps to 280, and a third is refused at max width
	# without spending a charge.
	check_eq(controller.active_platform.width, 220.0, "specials: active platform is 220 wide before the Width Boost")
	check_eq(controller.activate_width_boost(), true, "specials: Width Boost activates with charges")
	check_eq(controller.powerups.width_count, 0, "specials: Width Boost spends one charge")
	check_eq(controller.active_platform.width, 260.0, "specials: Width Boost widens 220 -> 260")
	check_eq(controller.activate_width_boost(), false, "specials: Width Boost with 0 charges refuses")
	controller.powerups.width_count = 1
	check_eq(controller.activate_width_boost(), true, "specials: Width Boost activates again with a fresh charge")
	check_eq(controller.active_platform.width, 280.0, "specials: Width Boost caps at the 280 base width (260 + 40 -> 280)")
	check_eq(controller.powerups.width_count, 0, "specials: second Width Boost spends its charge")
	# At max width the activation is refused WITHOUT spending a charge.
	controller.powerups.width_count = 1
	check_eq(controller.activate_width_boost(), false, "specials: Width Boost refuses at max width")
	check_eq(controller.powerups.width_count, 1, "specials: refused Width Boost spends no charge")

	# HUD buttons never drop: narrow the tower again (GOOD, +30 — the
	# survivor is limited by the 220-wide platform below, so the new
	# mover is 220 wide), then press both power-up buttons through their
	# real `pressed` signal. Height and score must not move at all; both
	# charges are spent and the effects apply (Slow Motion active,
	# platform widened 220 -> 260).
	_place_at(controller, controller.top_platform.position.x + 30.0)
	controller.drop_active_platform()
	check_eq(controller.height, 12, "specials: height 12 before the button test")
	check_eq(controller.score, 6150, "specials: score 6150 before the button test")
	check_eq(controller.active_platform.width, 220.0, "specials: new mover is 220 wide before the button test")
	controller.powerups.slow_mo_count = 1
	var h_before: int = controller.height
	var s_before: int = controller.score
	hud._slow_mo_button.emit_signal("pressed")
	check_eq(controller.height, h_before, "specials: SLOW-MO button press drops nothing")
	check_eq(controller.score, s_before, "specials: SLOW-MO button press changes no score")
	check_eq(controller.powerups.slow_mo_count, 0, "specials: SLOW-MO button spends its charge")
	check_eq(controller.powerups.slow_mo_active(), true, "specials: SLOW-MO button activates Slow Motion")
	hud._width_button.emit_signal("pressed")
	check_eq(controller.height, h_before, "specials: WIDTH+ button press drops nothing")
	check_eq(controller.score, s_before, "specials: WIDTH+ button press changes no score")
	check_eq(controller.powerups.width_count, 0, "specials: WIDTH+ button spends its charge")
	check_eq(controller.active_platform.width, 260.0, "specials: WIDTH+ button widens the platform 220 -> 260")
	controller.powerups.tick(6.0)

	# Restart keeps the inventory (set explicitly here) and clears the
	# Slow Motion timer.
	controller.powerups.slow_mo_count = 2
	controller.powerups.width_count = 1
	main._restart()
	check_eq(controller.powerups.slow_mo_count, 2, "specials: restart keeps the Slow Motion inventory")
	check_eq(controller.powerups.width_count, 1, "specials: restart keeps the Width Boost inventory")
	check_eq(controller.powerups.slow_mo_active(), false, "specials: restart clears the Slow Motion timer")
	check_eq(controller.height, 0, "specials: restart resets the height")

	main.queue_free()
	return true


## Position the active moving platform at an absolute world x (the platform
## only moves in _process, so setting it synchronously before drop() is
## deterministic — no frame runs in between).
func _place_at(controller: StackController, x: float) -> void:
	controller.active_platform.position.x = x


# --- Live best tracking (refinement, 8 Dec playtest) ---
# Root cause of the Stage 2 recording's BEST 0: the best was only updated
# in _on_game_over, never on placement — so the HUD showed the boot value
# for a whole run while the score climbed past it, then jumped at the
# miss. Now the record updates the moment it is beaten (label + memory +
# save file), survives an in-game restart, and survives a fresh Main
# instance loading the save (the headless stand-in for a browser refresh).
func test_best_live_update() -> bool:
	SaveManager.save_best(1000, 5, 2)
	var main_scene: PackedScene = load("res://main.tscn")
	var main: Node2D = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var controller: StackController = main.get_node("World/StackController")
	var hud: Hud = main.get_node("HUD")
	check_eq(main.best_score, 1000, "best-live: boots with the saved best 1000")
	check_eq(hud._best_val, 1000, "best-live: HUD shows the saved best 1000 at boot")
	check_eq(hud._best_label.text, "BEST  1000", "best-live: HUD best label text at boot")

	# First Perfect: 250 — below the record, nothing changes.
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(controller.score, 250, "best-live: score 250 after first Perfect")
	check_eq(main.best_score, 1000, "best-live: best stays 1000 while the score is below it")
	check_eq(hud._best_val, 1000, "best-live: HUD best stays 1000 while the score is below it")

	# Three more perfects: 500, 875, 1250. The record is beaten at 1250.
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(controller.score, 875, "best-live: score 875 after 3 perfects")
	check_eq(main.best_score, 1000, "best-live: best still 1000 at score 875")
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(controller.score, 1250, "best-live: score 1250 after 4 perfects")
	check_eq(main.best_score, 1250, "best-live: best updates LIVE to 1250 the moment it is beaten")
	check_eq(hud._best_val, 1250, "best-live: HUD best updates LIVE to 1250")
	check_eq(int(SaveManager.load_best()["best_score"]), 1250, "best-live: save file already holds 1250 (written on the beating placement, not at game over)")

	# In-game restart keeps the record (score resets, best does not).
	main._restart()
	check_eq(controller.score, 0, "best-live: score resets to 0 on restart")
	check_eq(main.best_score, 1250, "best-live: best survives an in-game restart")
	check_eq(hud._best_val, 1250, "best-live: HUD best survives an in-game restart")

	# A fresh Main instance loading the same save (the headless stand-in
	# for a full browser refresh) must boot with the record intact.
	main.queue_free()
	await process_frame
	await process_frame
	var main2: Node2D = main_scene.instantiate()
	root.add_child(main2)
	await process_frame
	await process_frame
	var controller2: StackController = main2.get_node("World/StackController")
	var hud2: Hud = main2.get_node("HUD")
	check_eq(main2.best_score, 1250, "best-live: a fresh Main boots with the saved best 1250 (refresh persistence)")
	check_eq(hud2._best_val, 1250, "best-live: HUD shows 1250 after the simulated refresh")

	# Beat it again in the new instance, then miss: the game-over panel
	# must still report NEW BEST! (the flag, not `score > best_score`,
	# because the live update already made them equal).
	for i in range(5):
		_place_at(controller2, controller2.top_platform.position.x)
		controller2.drop_active_platform()
	check_eq(controller2.score, 1750, "best-live: score 1750 after 5 perfects in the new instance")
	check_eq(main2.best_score, 1750, "best-live: best updates live to 1750 in the new instance")
	_place_at(controller2, controller2.top_platform.position.x + 2000.0)
	controller2.drop_active_platform()
	check_eq(main2.state, 1, "best-live: state GAME_OVER after the miss")
	check_eq(bool(main2._pending_game_over["new_best"]), true, "best-live: game-over panel reports NEW BEST! when the record was set this run")
	check_eq(int(SaveManager.load_best()["best_score"]), 1750, "best-live: save holds 1750 after game over")

	main2.queue_free()
	SaveManager.save_best(0, 0, 0)
	return true


# --- Camera framing (refinement, 8 Dec playtest) ---
# The old CAMERA_LEAD_Y 260 put the tower-top edge at screen y 620/720
# (86% down) on desktop — the top ~60% of the screen was empty sky.
# With the new lead the tower top sits just below centre and the moving
# platform in the upper third, clear of the HUD, on both viewports.
# NOTE: the headless viewport defaults to SQUARE (1280x1280), so the
# test sets the window size explicitly before measuring screen positions.
func test_camera_framing() -> bool:
	check_eq(GameConfig.CAMERA_LEAD_Y, 60.0, "framing: CAMERA_LEAD_Y is 60")
	var main_scene: PackedScene = load("res://main.tscn")
	var main: Node2D = main_scene.instantiate()
	root.add_child(main)
	root.size = Vector2(1280, 720)
	await process_frame
	await process_frame
	var controller: StackController = main.get_node("World/StackController")
	var camera: CameraController = main.get_node("Camera2D")

	# The camera target always sits exactly one lead above the tower top.
	check_eq(camera.target_y, controller.tower_top_y() - GameConfig.CAMERA_LEAD_Y, "framing: camera target is one lead above the tower top")
	camera.snap_to_target()
	var vp: Vector2 = main.get_viewport().get_visible_rect().size
	check_eq(vp, Vector2(1280, 720), "framing: desktop viewport is 1280x720")
	var tower_top_screen_y: float = (controller.tower_top_y() - camera.position.y) + vp.y * 0.5
	var tower_frac: float = tower_top_screen_y / vp.y
	check(tower_frac > 0.5 and tower_frac < 0.65, "framing: desktop tower top sits in the middle band (%.2f of screen height)" % tower_frac)
	# The moving platform (top edge) sits above the tower top and below
	# the HUD (which ends ~135 px down on desktop). Refinement round 2:
	# the travel gap is one platform height (36), so the mover's top edge
	# sits exactly PLATFORM_GAP + 1.5 * PLATFORM_HEIGHT above the tower
	# top — 420 - 36 - 54 = 330 on desktop, just above the tower.
	var mover_top_screen_y: float = (controller.active_platform.position.y - GameConfig.PLATFORM_HEIGHT * 0.5 - camera.position.y) + vp.y * 0.5
	check(mover_top_screen_y < tower_top_screen_y, "framing: moving platform is above the tower top")
	check(mover_top_screen_y > 170.0, "framing: moving platform clears the HUD (top edge at %.0f px)" % mover_top_screen_y)
	check(absf(mover_top_screen_y - (tower_top_screen_y - GameConfig.PLATFORM_GAP - GameConfig.PLATFORM_HEIGHT)) < 1.0, "framing: moving platform top edge sits one platform-height above the tower top (%.0f px, tower top %.0f)" % [mover_top_screen_y, tower_top_screen_y])

	# After 10 perfects the camera has followed the tower up, and the
	# framing is unchanged: same middle-band tower top, same moving
	# platform position relative to it. The drops are synchronous (no
	# frames elapse), so the target must be refreshed explicitly first —
	# Main._process normally does this every frame.
	for i in range(10):
		_place_at(controller, controller.top_platform.position.x)
		controller.drop_active_platform()
	main._update_camera_target()
	camera.snap_to_target()
	check_eq(camera.target_y, controller.tower_top_y() - GameConfig.CAMERA_LEAD_Y, "framing: camera target follows the tower after 10 perfects")
	var tower_top_screen_y2: float = (controller.tower_top_y() - camera.position.y) + vp.y * 0.5
	check(absf(tower_top_screen_y2 - tower_top_screen_y) < 1.0, "framing: tower-top screen position is unchanged at height 10 (%.0f px)" % tower_top_screen_y2)
	var mover_top_screen_y2: float = (controller.active_platform.position.y - GameConfig.PLATFORM_HEIGHT * 0.5 - camera.position.y) + vp.y * 0.5
	check(absf(mover_top_screen_y2 - mover_top_screen_y) < 1.0, "framing: moving-platform screen position is unchanged at height 10 (%.0f px)" % mover_top_screen_y2)

	# Portrait branch: a taller-than-wide viewport zooms the camera in
	# (1.5x) and clamps the moving platform's travel to the visible span.
	root.size = Vector2(390, 844)
	await process_frame
	main._update_camera_target()
	check_eq(camera.zoom, Vector2(GameConfig.PORTRAIT_ZOOM, GameConfig.PORTRAIT_ZOOM), "framing: portrait viewport zooms the camera to 1.5x")
	check(controller.visible_half_width > 0.0, "framing: portrait clamps the moving platform travel to the visible span")
	check_eq(camera.target_y, controller.tower_top_y() - GameConfig.CAMERA_LEAD_Y, "framing: camera target formula is unchanged on portrait")

	# Restore the desktop viewport for the tests that follow.
	root.size = Vector2(1280, 720)
	main.queue_free()
	return true


# --- Travel gap (refinement round 2, 8 Dec playtest) ---
# Tobex: even on a fresh run the moving platform sat far above the tower
# (150 px of air). The gap is now exactly one platform height (36 px),
# so the platform hovers just above the tower, ready for placement.
# Landing geometry is unchanged: the survivor still lands flush
# (gap == 0) — only the spawn/travel height moved.
func test_travel_gap() -> bool:
	check_eq(GameConfig.PLATFORM_GAP, 36.0, "travel gap: PLATFORM_GAP is one platform height (36 px)")
	var main_scene: PackedScene = load("res://main.tscn")
	var main: Node2D = main_scene.instantiate()
	root.add_child(main)
	root.size = Vector2(1280, 720)
	await process_frame
	await process_frame
	var controller: StackController = main.get_node("World/StackController")

	# The mover spawns with its centre exactly one platform height + one
	# gap above the tower-top platform's centre.
	var expected_y: float = controller.top_platform.position.y - GameConfig.PLATFORM_HEIGHT - GameConfig.PLATFORM_GAP
	check_eq(controller.active_platform.position.y, expected_y, "travel gap: mover spawns one platform height above the tower top")
	# Its bottom edge sits exactly PLATFORM_GAP above the tower-top edge,
	# and it never overlaps the tower.
	var mover_bottom: float = controller.active_platform.position.y + GameConfig.PLATFORM_HEIGHT * 0.5
	check_eq(mover_bottom, controller.tower_top_y() - GameConfig.PLATFORM_GAP, "travel gap: mover bottom edge is exactly PLATFORM_GAP above the tower top")
	check(mover_bottom < controller.tower_top_y(), "travel gap: mover never overlaps the tower")

	# After a perfect drop the next mover spawns at the same gap above
	# the NEW tower top, and the survivor lands flush (gap == 0).
	var base_top_before: float = controller.tower_top_y()
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	var expected_y2: float = controller.top_platform.position.y - GameConfig.PLATFORM_HEIGHT - GameConfig.PLATFORM_GAP
	check_eq(controller.active_platform.position.y, expected_y2, "travel gap: mover re-spawns at the same gap after a placement")
	var survivor_bottom: float = controller.top_platform.position.y + GameConfig.PLATFORM_HEIGHT * 0.5
	check_eq(survivor_bottom, base_top_before, "travel gap: survivor lands flush on the platform below (gap == 0)")

	# After 10 perfects the gap is still the same above a tall tower.
	for i in range(9):
		_place_at(controller, controller.top_platform.position.x)
		controller.drop_active_platform()
	var mover_bottom2: float = controller.active_platform.position.y + GameConfig.PLATFORM_HEIGHT * 0.5
	check_eq(mover_bottom2, controller.tower_top_y() - GameConfig.PLATFORM_GAP, "travel gap: gap is unchanged at height 10")
	main.queue_free()
	return true


func test_save_manager() -> bool:
	SaveManager.save_best(1234, 7, 5)
	var loaded: Dictionary = SaveManager.load_best()
	check_eq(int(loaded["best_score"]), 1234, "save: best score round-trips")
	check_eq(int(loaded["best_height"]), 7, "save: best height round-trips")
	check_eq(int(loaded["best_combo"]), 5, "save: best combo round-trips")
	# Old saves without the best_combo key must still load (default 0).
	var f2 := FileAccess.open(GameConfig.SAVE_PATH, FileAccess.WRITE)
	f2.store_string(JSON.stringify({"best_score": 999, "best_height": 4}))
	f2.close()
	var legacy: Dictionary = SaveManager.load_best()
	check_eq(int(legacy["best_score"]), 999, "save: legacy file without best_combo loads the score")
	check_eq(int(legacy["best_combo"]), 0, "save: legacy file without best_combo defaults to 0")
	# Corrupt data must not crash and must fall back to zeros.
	var f := FileAccess.open(GameConfig.SAVE_PATH, FileAccess.WRITE)
	f.store_string("this is not json {{{")
	f.close()
	var corrupt: Dictionary = SaveManager.load_best()
	check_eq(int(corrupt["best_score"]), 0, "save: corrupt file falls back to best 0")
	check_eq(int(corrupt["best_height"]), 0, "save: corrupt file falls back to height 0")
	check_eq(int(corrupt["best_combo"]), 0, "save: corrupt file falls back to combo 0")
	# Leave a clean state behind.
	SaveManager.save_best(0, 0)
	return true


# --- Stage 4: Sky World ---
# Phase bands (GameConfig): day 0-9, blend 10-14, sunset 14-21, blend
# 22-26, twilight 26-33, blend 34-38, night 38+. phase_for_height is a
# pure function of height, so the bands are pinned exactly here.
func test_sky_phase_bands() -> void:
	check_eq(SkyWorld.phase_for_height(0), 0.0, "sky: phase at height 0 is day (0.0)")
	check_eq(SkyWorld.phase_for_height(9), 0.0, "sky: phase at height 9 is still day")
	check_eq(SkyWorld.phase_for_height(10), 0.0, "sky: blend starts at height 10")
	check_eq(SkyWorld.phase_for_height(12), 0.5, "sky: phase at height 12 is mid day->sunset (0.5)")
	check_eq(SkyWorld.phase_for_height(14), 1.0, "sky: phase at height 14 is sunset (1.0)")
	check_eq(SkyWorld.phase_for_height(21), 1.0, "sky: phase at height 21 is still sunset")
	check_eq(SkyWorld.phase_for_height(24), 1.5, "sky: phase at height 24 is mid sunset->twilight (1.5)")
	check_eq(SkyWorld.phase_for_height(26), 2.0, "sky: phase at height 26 is twilight (2.0)")
	check_eq(SkyWorld.phase_for_height(33), 2.0, "sky: phase at height 33 is still twilight")
	check_eq(SkyWorld.phase_for_height(36), 2.5, "sky: phase at height 36 is mid twilight->night (2.5)")
	check_eq(SkyWorld.phase_for_height(38), 3.0, "sky: phase at height 38 is night (3.0)")
	check_eq(SkyWorld.phase_for_height(100), 3.0, "sky: phase at height 100 stays night")
	# Monotonic: the sky never goes backwards as the tower grows.
	var prev: float = 0.0
	for h in range(0, 61):
		var p: float = SkyWorld.phase_for_height(h)
		check(p >= prev, "sky: phase never decreases (h=%d, %.2f >= %.2f)" % [h, p, prev])
		prev = p
	# Palette endpoints are the documented colours.
	check_eq(SkyWorld.phase_top_color(0.0), Color("#3D8FD1"), "sky: day top colour")
	check_eq(SkyWorld.phase_bottom_color(0.0), Color("#BFE8FF"), "sky: day horizon colour")
	check_eq(SkyWorld.phase_top_color(1.0), Color("#5B4B8A"), "sky: sunset top colour")
	check_eq(SkyWorld.phase_bottom_color(1.0), Color("#FF9E57"), "sky: sunset horizon colour")
	check_eq(SkyWorld.phase_top_color(2.0), Color("#1F2A4A"), "sky: twilight top colour")
	check_eq(SkyWorld.phase_top_color(3.0), Color("#0B1026"), "sky: night top colour")
	check_eq(SkyWorld.phase_bottom_color(3.0), Color("#1E2A4A"), "sky: night horizon colour")
	# Mid-blend lerps exactly halfway between the two palettes.
	var mid_top: Color = Color("#3D8FD1").lerp(Color("#5B4B8A"), 0.5)
	check_eq(SkyWorld.phase_top_color(0.5), mid_top, "sky: mid-blend top colour is the exact lerp")
	# Clouds fade toward night (alpha drops) instead of staying bright.
	check(SkyWorld.cloud_tint(0.0).a > SkyWorld.cloud_tint(3.0).a, "sky: clouds fade toward night (alpha %.2f -> %.2f)" % [SkyWorld.cloud_tint(0.0).a, SkyWorld.cloud_tint(3.0).a])


## The browser tests identify platforms by exact palette colours. No sky
## colour (any phase top/bottom, sun, moon, island rock/grass/tree) may
## sit within the detection tolerance of any platform colour, or the sky
## itself would read as a platform. Threshold: the closest platform
## colour must differ by more than 30/255 on at least one channel.
func test_sky_palette_separation() -> void:
	var platform_colors: Array[Color] = []
	platform_colors.append_array(GameConfig.PLATFORM_COLORS)
	platform_colors.append(GameConfig.GOLDEN_COLOR)
	platform_colors.append(GameConfig.SPEED_COLOR)
	platform_colors.append(GameConfig.BASE_COLOR)
	var sky_colors: Array[Color] = []
	sky_colors.append_array(GameConfig.SKY_PHASE_TOP)
	sky_colors.append_array(GameConfig.SKY_PHASE_BOTTOM)
	sky_colors.append(Color("#FFD94D"))  # sun (day)
	sky_colors.append(Color("#FF7A3D"))  # sun (setting)
	sky_colors.append(Color("#F4F1DE"))  # moon
	sky_colors.append(Color("#8A5A3B"))  # island rock
	sky_colors.append(Color("#4A7C43"))  # island grass
	sky_colors.append(Color("#2E6B2E"))  # island tree
	sky_colors.append(Color("#6B4423"))  # island trunk
	for sc in sky_colors:
		var min_d: float = 1.0
		for pc in platform_colors:
			var d: float = maxf(maxf(absf(sc.r - pc.r), absf(sc.g - pc.g)), absf(sc.b - pc.b))
			min_d = minf(min_d, d)
		check(min_d > 30.0 / 255.0, "sky: colour %s is separated from every platform colour (closest %.0f/255)" % [sc.to_html(), min_d * 255.0])


## Stage 4 is visual only: every gameplay number from Stages 1-3 must be
## exactly what the earlier suites pinned.
func test_stage4_no_gameplay_changes() -> void:
	check_eq(GameConfig.PLATFORM_GAP, 36.0, "s4: PLATFORM_GAP still 36")
	check_eq(GameConfig.CAMERA_LEAD_Y, 60.0, "s4: CAMERA_LEAD_Y still 60")
	check_eq(GameConfig.SCORE_PERFECT, 250, "s4: Perfect still 250")
	check_eq(GameConfig.SCORE_GOOD, 150, "s4: Good still 150")
	check_eq(GameConfig.SCORE_NORMAL, 100, "s4: Normal still 100")
	check_eq(GameConfig.GOLDEN_BONUS, 500, "s4: Golden bonus still 500")
	check_eq(GameConfig.SPEED_BONUS, 200, "s4: Speed bonus still 200")
	check_eq(GameConfig.POWERUP_MAX_INVENTORY, 3, "s4: power-up cap still 3")
	check_eq(GameConfig.GOLDEN_COLOR, Color("#FFB800"), "s4: Golden colour preserved")
	check_eq(GameConfig.SPEED_COLOR, Color("#FF5722"), "s4: Speed colour preserved")
	check_eq(GameConfig.BASE_SPEED, 220.0, "s4: base speed still 220")
	check_eq(GameConfig.MAX_SPEED, 520.0, "s4: max speed still 520")


## SkyWorld is present in the main scene with its full population, the
## phase follows the tower height, and the readability hooks (HUD text
## outline, banner backing panel) are in place for every sky phase.
func test_sky_world_scene() -> bool:
	var main_scene: PackedScene = load("res://main.tscn")
	var main: Node2D = main_scene.instantiate()
	root.add_child(main)
	root.size = Vector2(1280, 720)
	await process_frame
	await process_frame
	await process_frame
	var sky: SkyWorld = main.get_node("SkyWorld")
	check(sky != null, "sky: SkyWorld node exists in the main scene")
	check_eq(sky.get_child_count(), 1 + GameConfig.SKY_MAX_CLOUDS + GameConfig.SKY_MAX_ISLANDS + GameConfig.SKY_MAX_BIRDS, "sky: SkyWorld has background + 8 clouds + 4 islands + 3 birds")
	check(sky._background != null, "sky: background node exists")
	check_eq(sky.height, 0, "sky: height starts at 0")
	check_eq(sky._phase, 0.0, "sky: phase is day (0.0) at height 0")
	# Clouds and islands are spread across the screen at boot (no empty sky).
	var cloud_on_screen: int = 0
	for c in sky._clouds:
		var sp: Vector2 = sky._screen_pos(c, main.get_node("Camera2D"), Vector2(1280, 720), 1.0)
		if sp.y > -160.0 and sp.y < 880.0:
			cloud_on_screen += 1
	check(cloud_on_screen >= 6, "sky: at least 6 of 8 clouds on screen at boot (%d)" % cloud_on_screen)
	# Driving the height moves the phase (Main hands the height over).
	var controller: StackController = main.get_node("World/StackController")
	for i in range(12):
		_place_at(controller, controller.top_platform.position.x)
		controller.drop_active_platform()
	await process_frame
	await process_frame
	check_eq(controller.height, 12, "sky: height 12 after 12 perfects")
	check_eq(sky._phase, 0.5, "sky: phase is 0.5 at height 12 (mid day->sunset)")
	# Readability hooks: the HUD text carries a dark outline and the
	# announcement banner sits on a dark translucent panel, so both stay
	# legible against every sky phase (bright day and dark night alike).
	var hud: Hud = main.get_node("HUD")
	check(hud._score_label.get_theme_constant("outline_size") >= 5, "sky: HUD score label has a dark outline (>= 5)")
	var panel_style: StyleBoxFlat = hud._announce_panel.get_theme_stylebox("panel") as StyleBoxFlat
	check(panel_style != null and panel_style.bg_color.a >= 0.5, "sky: announcement banner has a dark backing panel (alpha %.2f)" % (panel_style.bg_color.a if panel_style != null else 0.0))
	main.queue_free()
	return true


## Camera tracking over a LONG run (height 0 -> 40). The camera formula
## is unchanged, but Stage 4 must prove the framing holds at every
## height — not just at the start — because the sky phases change under
## the tower as it climbs. 40 perfects (synchronous drops, same helper
## as test_camera_framing) with framing checks at 0 / 12 / 24 / 38,
## plus a portrait pass at the end.
func test_sky_camera_long_run() -> bool:
	var main_scene: PackedScene = load("res://main.tscn")
	var main: Node2D = main_scene.instantiate()
	root.add_child(main)
	root.size = Vector2(1280, 720)
	await process_frame
	await process_frame
	var controller: StackController = main.get_node("World/StackController")
	var camera: CameraController = main.get_node("Camera2D")
	var sky: SkyWorld = main.get_node("SkyWorld")
	var vp: Vector2 = Vector2(1280, 720)
	var at_heights: Array[int] = [0, 12, 24, 38]
	for target_h in at_heights:
		while controller.height < target_h:
			_place_at(controller, controller.top_platform.position.x)
			controller.drop_active_platform()
		main._update_camera_target()
		camera.snap_to_target()
		await process_frame
		await process_frame
		var tower_top_screen_y: float = (controller.tower_top_y() - camera.position.y) + vp.y * 0.5
		var frac: float = tower_top_screen_y / vp.y
		check(frac > 0.5 and frac < 0.65, "sky-long: tower top in the middle band at height %d (%.2f)" % [target_h, frac])
		var mover_top: float = (controller.active_platform.position.y - GameConfig.PLATFORM_HEIGHT * 0.5 - camera.position.y) + vp.y * 0.5
		check(mover_top < tower_top_screen_y, "sky-long: mover above the tower top at height %d" % target_h)
		check(mover_top > 170.0, "sky-long: mover clears the HUD at height %d (top %.0f)" % [target_h, mover_top])
		check_eq(sky._phase, SkyWorld.phase_for_height(target_h), "sky-long: SkyWorld phase matches the height at %d (%.1f)" % [target_h, sky._phase])
	# Two more perfects to reach height 40 (full night).
	while controller.height < 40:
		_place_at(controller, controller.top_platform.position.x)
		controller.drop_active_platform()
	main._update_camera_target()
	camera.snap_to_target()
	await process_frame
	await process_frame
	check_eq(sky._phase, 3.0, "sky-long: phase is full night (3.0) at height 40")
	check_eq(controller.height, 40, "sky-long: reached height 40")
	# Portrait at height 40: same framing, zoomed in.
	root.size = Vector2(390, 844)
	await process_frame
	main._update_camera_target()
	camera.snap_to_target()
	check_eq(camera.zoom, Vector2(GameConfig.PORTRAIT_ZOOM, GameConfig.PORTRAIT_ZOOM), "sky-long: portrait zoom 1.5x at height 40")
	var vp2: Vector2 = main.get_viewport().get_visible_rect().size
	var tower_top_p: float = (controller.tower_top_y() - camera.position.y) * camera.zoom.x + vp2.y * 0.5
	var frac2: float = tower_top_p / vp2.y
	check(frac2 > 0.45 and frac2 < 0.65, "sky-long: portrait tower top in the middle band at height 40 (%.2f)" % frac2)
	root.size = Vector2(1280, 720)
	main.queue_free()
	return true


# ================================================================ Stage 5

# --- Leaderboard: add / sort / cap / persistence / corrupt fallback ---
func test_leaderboard() -> void:
	DirAccess.remove_absolute(GameConfig.LEADERBOARD_PATH)
	var lb := Leaderboard.new()
	check_eq(lb.add(0, 5), -1, "lb: a 0-score run is never recorded")
	check_eq(lb.entries.size(), 0, "lb: list stays empty after a 0-score add")
	check_eq(lb.add(500, 3), 0, "lb: first entry lands at rank 0")
	check_eq(lb.add(1200, 8), 0, "lb: a higher score takes rank 0")
	check_eq(lb.add(800, 5), 1, "lb: a middle score lands at rank 1")
	check_eq(int(lb.top()[0]["score"]), 1200, "lb: top entry is the highest score")
	check_eq(int(lb.top()[1]["score"]), 800, "lb: second entry is the middle score")
	check_eq(int(lb.top()[2]["score"]), 500, "lb: third entry is the lowest score")
	# Ties: same score, higher height ranks first.
	check_eq(lb.add(800, 9), 1, "lb: tie on score, higher height ranks first")
	check_eq(int(lb.top()[1]["height"]), 9, "lb: the 800/height-9 entry sits above 800/height-5")
	check_eq(int(lb.top()[2]["height"]), 5, "lb: the 800/height-5 entry sits below it")
	# Exact duplicate: kept, stable order (earlier first).
	check_eq(lb.add(800, 9), 2, "lb: an exact duplicate is kept, after the earlier one")
	check_eq(lb.entries.size(), 5, "lb: 5 entries after the duplicate")
	# Cap at 10: 5 entries + 6 more = 11, so the worst (500) drops out
	# and the worst kept is 700. A lower score then does not get in and
	# does not disturb the list; a better score pushes the worst out.
	for s in [2000, 1500, 1100, 1000, 900, 700]:
		lb.add(s, 4)
	check_eq(lb.entries.size(), 10, "lb: list caps at 10 entries")
	check_eq(int(lb.top()[9]["score"]), 700, "lb: the worst entry kept is 700 (the 500 dropped out)")
	var before: Array[Dictionary] = lb.top()
	check_eq(lb.add(100, 1), -1, "lb: a low score does not make a full Top 10")
	check(lb.top() == before, "lb: a rejected low score leaves the list unchanged")
	check_eq(lb.add(750, 2), 9, "lb: a 750 lands at rank 9 and pushes the 700 out")
	check_eq(int(lb.top()[9]["score"]), 750, "lb: the 700 is gone after the 750 arrives")
	check_eq(lb.best_index(), 0, "lb: personal best is the top entry (2000)")
	# Persistence round-trip.
	lb.save()
	var lb2: Leaderboard = Leaderboard.load_leaderboard()
	check_eq(lb2.entries.size(), 10, "lb: saved list round-trips (10 entries)")
	check_eq(int(lb2.top()[0]["score"]), 2000, "lb: saved top entry is 2000")
	check_eq(int(lb2.top()[9]["score"]), 750, "lb: saved worst entry is 750")
	check_eq(lb2.best_index(), 0, "lb: best index survives the round-trip")
	# Corrupt data falls back to an empty list, never crashes.
	var f := FileAccess.open(GameConfig.LEADERBOARD_PATH, FileAccess.WRITE)
	f.store_string("not json {{{")
	f.close()
	var lb3: Leaderboard = Leaderboard.load_leaderboard()
	check_eq(lb3.entries.size(), 0, "lb: corrupt file falls back to an empty list")
	check_eq(lb3.best_index(), -1, "lb: empty list has no best entry")
	# Missing file is the same as empty.
	DirAccess.remove_absolute(GameConfig.LEADERBOARD_PATH)
	var lb4: Leaderboard = Leaderboard.load_leaderboard()
	check_eq(lb4.entries.size(), 0, "lb: missing file loads as an empty list")


# --- Settings: defaults, clamping, mute, persistence, corrupt fallback ---
func test_settings() -> bool:
	DirAccess.remove_absolute(GameConfig.SETTINGS_PATH)
	var s := SettingsManager.new()
	check_eq(s.music_volume, 80, "settings: music defaults to 80")
	check_eq(s.sfx_volume, 80, "settings: SFX defaults to 80")
	check_eq(s.music_muted, false, "settings: music starts unmuted")
	check_eq(s.sfx_muted, false, "settings: SFX starts unmuted")
	check_eq(s.effective_music_volume(), 80, "settings: effective music is 80 unmuted")
	s.set_music_volume(150)
	check_eq(s.music_volume, 100, "settings: music volume clamps to 100")
	s.set_sfx_volume(-5)
	check_eq(s.sfx_volume, 0, "settings: SFX volume clamps to 0")
	s.set_music_volume(45)
	s.music_muted = true
	check_eq(s.effective_music_volume(), 0, "settings: muted music is effectively 0")
	s.music_muted = false
	check_eq(s.effective_music_volume(), 45, "settings: unmuted music is 45 again")
	s.save()
	var s2: SettingsManager = SettingsManager.load_settings()
	check_eq(s2.music_volume, 45, "settings: music volume round-trips")
	check_eq(s2.sfx_volume, 0, "settings: SFX volume round-trips")
	check_eq(s2.music_muted, false, "settings: music mute round-trips")
	# The settings screen reflects the saved values and writes back.
	var main_scene: PackedScene = load("res://main.tscn")
	var main: Node2D = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var menus: Menus = main.get_node("Menus")
	menus.show_settings()
	check_eq(int(menus._music_slider.value), 45, "settings: music slider shows the saved 45")
	check_eq(int(menus._sfx_slider.value), 0, "settings: SFX slider shows the saved 0")
	menus._music_slider.value = 60.0
	check_eq(main.settings.music_volume, 60, "settings: moving the slider updates the stored volume")
	check_eq(int(SettingsManager.load_settings().music_volume), 60, "settings: slider change persists to disk")
	menus._music_mute.button_pressed = true
	check_eq(main.settings.music_muted, true, "settings: mute toggle updates the stored flag")
	check_eq(SettingsManager.load_settings().music_muted, true, "settings: mute toggle persists to disk")
	main.queue_free()
	# Corrupt data falls back to defaults.
	var f := FileAccess.open(GameConfig.SETTINGS_PATH, FileAccess.WRITE)
	f.store_string("garbage {{{")
	f.close()
	var s3: SettingsManager = SettingsManager.load_settings()
	check_eq(s3.music_volume, 80, "settings: corrupt file falls back to music 80")
	check_eq(s3.sfx_volume, 80, "settings: corrupt file falls back to SFX 80")
	DirAccess.remove_absolute(GameConfig.SETTINGS_PATH)
	return true


# --- Tutorial persistence: no file = not seen; save round-trips ---
func test_tutorial_progress() -> void:
	DirAccess.remove_absolute(GameConfig.PROGRESS_PATH)
	check_eq(bool(SaveManager.load_progress()["tutorial_seen"]), false, "tutorial: no progress file counts as not-seen")
	SaveManager.save_progress(true)
	check_eq(bool(SaveManager.load_progress()["tutorial_seen"]), true, "tutorial: seen round-trips")
	SaveManager.save_progress(false)
	check_eq(bool(SaveManager.load_progress()["tutorial_seen"]), false, "tutorial: unseen round-trips")
	var f := FileAccess.open(GameConfig.PROGRESS_PATH, FileAccess.WRITE)
	f.store_string("broken {{{")
	f.close()
	check_eq(bool(SaveManager.load_progress()["tutorial_seen"]), false, "tutorial: corrupt file falls back to not-seen")
	SaveManager.save_progress(true)


# --- Tutorial flow: real placements advance the steps, fallbacks stop stalls ---
func test_tutorial_flow() -> bool:
	SaveManager.save_progress(false)
	DirAccess.remove_absolute(GameConfig.LEADERBOARD_PATH)
	SaveManager.save_best(0, 0, 0)
	var main_scene: PackedScene = load("res://main.tscn")
	var main: Node2D = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var controller: StackController = main.get_node("World/StackController")
	var menus: Menus = main.get_node("Menus")
	controller.specials_enabled = false
	check_eq(main._tutorial_seen, false, "tutorial: fresh save has not seen it")
	main.start_game(false)
	check(menus.is_tutorial_visible(), "tutorial: shows automatically on first play")
	check_eq(main._tutorial_step, 0, "tutorial: starts at step 0")
	check(menus._tutorial_label.text.contains("drop"), "tutorial: step 0 tells the player how to drop")

	# Step 0: any placement advances to step 1.
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(main._tutorial_step, 1, "tutorial: the first drop advances to step 1")
	check(menus._tutorial_label.text.contains("PERFECT"), "tutorial: step 1 explains Perfect placement")
	# Step 1: one non-Perfect shows the tip and stays on step 1.
	_place_at(controller, controller.top_platform.position.x + 30.0)
	var g1: Dictionary = controller.drop_active_platform()
	check_eq(int(g1["grade"]), StackMath.Grade.GOOD, "tutorial: offset 30 grades GOOD")
	check_eq(main._tutorial_step, 1, "tutorial: a Good does not finish step 1")
	check(menus._tutorial_label.text.contains("Close"), "tutorial: a tip shows after the first non-Perfect")
	# Step 1: a second non-Perfect advances via the fallback (never stalls).
	_place_at(controller, controller.top_platform.position.x + 30.0)
	controller.drop_active_platform()
	check_eq(main._tutorial_step, 2, "tutorial: 2 non-Perfects advance step 1 via the fallback")
	check(menus._tutorial_label.text.contains("CUT AWAY"), "tutorial: step 2 explains overhang cutting")
	# Step 2: a Perfect (no cut) does not finish it...
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(main._tutorial_step, 2, "tutorial: a Perfect does not finish step 2 (no cut happened)")
	# ...but a second placement without a cut finishes via the fallback.
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check(menus.is_tutorial_visible(), "tutorial: the 'You're ready!' message shows after step 2")
	check(menus._tutorial_label.text.contains("ready"), "tutorial: the final message says the player is ready")
	check_eq(main._tutorial_seen, true, "tutorial: completion is persisted")
	check_eq(bool(SaveManager.load_progress()["tutorial_seen"]), true, "tutorial: completion survives a reload of the file")
	# GOT IT dismisses the overlay.
	menus.tutorial_done_requested.emit()
	check_eq(menus.is_tutorial_visible(), false, "tutorial: GOT IT dismisses the overlay")

	# A fresh Main does not show the tutorial again.
	main.queue_free()
	await process_frame
	await process_frame
	var main2: Node2D = main_scene.instantiate()
	root.add_child(main2)
	await process_frame
	await process_frame
	var menus2: Menus = main2.get_node("Menus")
	main2.start_game(false)
	check_eq(menus2.is_tutorial_visible(), false, "tutorial: does not repeat after completion")
	main2.queue_free()
	await process_frame
	await process_frame

	# Skip path: reset to unseen, start, Skip marks it seen and hides it.
	SaveManager.save_progress(false)
	var main3: Node2D = main_scene.instantiate()
	root.add_child(main3)
	await process_frame
	await process_frame
	var menus3: Menus = main3.get_node("Menus")
	main3.start_game(false)
	check(menus3.is_tutorial_visible(), "tutorial: shows again when reset to unseen")
	menus3.tutorial_skip_requested.emit()
	check_eq(menus3.is_tutorial_visible(), false, "tutorial: Skip hides the overlay")
	check_eq(main3._tutorial_seen, true, "tutorial: Skip marks the tutorial seen")
	main3.queue_free()
	SaveManager.save_progress(true)
	return true


# --- Perfect count: only Perfects count, restart resets ---
func test_perfect_count() -> bool:
	DirAccess.remove_absolute(GameConfig.LEADERBOARD_PATH)
	SaveManager.save_progress(true)
	var main_scene: PackedScene = load("res://main.tscn")
	var main: Node2D = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var controller: StackController = main.get_node("World/StackController")
	controller.specials_enabled = false
	main.start_game(false)
	check_eq(controller.perfect_count, 0, "perfects: count starts at 0")
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(controller.perfect_count, 1, "perfects: a Perfect increments the count")
	_place_at(controller, controller.top_platform.position.x + 30.0)
	controller.drop_active_platform()
	check_eq(controller.perfect_count, 1, "perfects: a Good does not increment the count")
	_place_at(controller, controller.top_platform.position.x + 100.0)
	controller.drop_active_platform()
	check_eq(controller.perfect_count, 1, "perfects: a Normal does not increment the count")
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(controller.perfect_count, 2, "perfects: a second Perfect increments again")
	_place_at(controller, controller.top_platform.position.x + 2000.0)
	controller.drop_active_platform()
	check_eq(controller.perfect_count, 2, "perfects: a miss does not change the count")
	main._restart()
	check_eq(controller.perfect_count, 0, "perfects: restart resets the count")
	main.queue_free()
	DirAccess.remove_absolute(GameConfig.LEADERBOARD_PATH)
	return true


# --- Stage 5 end-to-end: menu -> play -> pause -> confirm -> results -> leaderboard -> menu ---
func test_stage5_main_flow() -> bool:
	DirAccess.remove_absolute(GameConfig.LEADERBOARD_PATH)
	SaveManager.save_progress(true)
	SaveManager.save_best(0, 0, 0)
	var main_scene: PackedScene = load("res://main.tscn")
	var main: Node2D = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var controller: StackController = main.get_node("World/StackController")
	var hud: Hud = main.get_node("HUD")
	var menus: Menus = main.get_node("Menus")
	controller.specials_enabled = false

	# Boots to the menu, HUD hidden, tower hidden behind it.
	check_eq(main.state, 2, "flow: boots to MENU state (2)")
	check_eq(menus.current_screen(), "menu", "flow: menu screen is current at boot")
	check(menus._menu_screen.visible, "flow: menu screen is visible at boot")
	check_eq(hud._gameplay_visible, false, "flow: HUD is hidden on the menu")
	check_eq(main.get_node("World").visible, false, "flow: tower is hidden behind the menu")

	# PLAY (via the menu's own signal) starts a run.
	menus.play_requested.emit()
	check_eq(main.state, 0, "flow: PLAY starts the game (PLAYING)")
	check_eq(menus.current_screen(), "", "flow: no menu screen is up during play")
	check_eq(hud._gameplay_visible, true, "flow: HUD is visible during play")
	check_eq(main.get_node("World").visible, true, "flow: tower is visible during play")

	# One Perfect, then arm Slow Motion and pause: platform and timer freeze.
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(controller.score, 250, "flow: score 250 after the first Perfect")
	controller.powerups.slow_mo_count = 1
	check_eq(controller.activate_slow_mo(), true, "flow: Slow Motion activates before the pause")
	var tl_before: float = controller.powerups.slow_mo_time_left
	var px_before: float = controller.active_platform.position.x
	hud._pause_button.emit_signal("pressed")
	check_eq(main.state, 3, "flow: PAUSE button pauses (PAUSED)")
	check_eq(paused, true, "flow: the tree is paused")
	check(menus._pause_screen.visible, "flow: pause menu is visible")
	await process_frame
	await process_frame
	await process_frame
	check_eq(controller.powerups.slow_mo_time_left, tl_before, "flow: Slow Motion timer does not tick while paused")
	check_eq(controller.active_platform.position.x, px_before, "flow: the platform does not move while paused")
	# Gameplay input is dead while paused.
	var h_before: int = controller.height
	main._try_drop()
	check_eq(controller.height, h_before, "flow: _try_drop is a no-op while paused")
	# Resume via the pause menu's own signal.
	menus.resume_requested.emit()
	check_eq(paused, false, "flow: Resume unpauses the tree")
	check_eq(main.state, 0, "flow: Resume returns to PLAYING")
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(controller.height, 2, "flow: dropping works again after Resume")

	# Esc resume (10 Dec 2026 browser bug): the viewport propagates one
	# keypress to Menus first, then Main. Menus must mark it handled, or
	# Main's own Escape handler instantly re-pauses the run it just
	# resumed — the browser showed Esc-to-resume leaving the game
	# paused, and Esc cancelling a dialog opening the pause menu.
	# Simulate the propagation order (Menus first, Main only if the
	# viewport still says the event is unhandled).
	hud._pause_button.emit_signal("pressed")
	check_eq(main.state, 3, "flow: PAUSE button pauses again for the Esc test")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	menus._unhandled_key_input(esc)
	check_eq(main.state, 0, "flow: Esc handled by Menus resumes the run")
	check_eq(paused, false, "flow: Esc resume unpauses the tree")
	check(root.is_input_handled(), "flow: Esc is marked handled so Main never re-pauses it")
	# The other direction: Esc while PLAYING pauses, and Menus (which
	# runs first in the viewport order) must not resume it — it does
	# nothing while no pause screen is up, then Main pauses.
	var esc2 := InputEventKey.new()
	esc2.keycode = KEY_ESCAPE
	esc2.pressed = true
	menus._unhandled_key_input(esc2)
	check_eq(main.state, 0, "flow: Esc while playing is ignored by Menus")
	main._unhandled_key_input(esc2)
	check_eq(main.state, 3, "flow: Esc while playing pauses (Main)")
	check_eq(paused, true, "flow: tree is paused after Esc")
	menus._unhandled_key_input(esc2)
	check_eq(main.state, 0, "flow: a second Esc while paused resumes again")

	# RESTART during a live run asks first; Cancel returns to the run.
	hud.restart_requested.emit()
	check(menus.is_confirm_visible(), "flow: RESTART during a run shows the abandon dialog")
	check_eq(paused, true, "flow: the tree pauses behind the dialog")
	check_eq(main.state, 0, "flow: state stays PLAYING behind the dialog")
	menus.confirm_cancelled.emit()
	check_eq(menus.is_confirm_visible(), false, "flow: Cancel hides the dialog")
	check_eq(paused, false, "flow: Cancel unpauses")
	check_eq(controller.height, 2, "flow: Cancel returns to the same run (height 2)")
	# Confirm really restarts.
	hud.restart_requested.emit()
	check(menus.is_confirm_visible(), "flow: RESTART shows the dialog again")
	menus.confirm_accepted.emit()
	check_eq(controller.height, 0, "flow: Confirm restarts the run (height 0)")
	check_eq(main.state, 0, "flow: state is PLAYING after the confirmed restart")
	check_eq(paused, false, "flow: tree is unpaused after the confirmed restart")

	# Results: three Perfects, then a miss. Run 1 already set the record
	# to 500, so run 2 must BEAT it (250+250+375 = 875 with the streak-3
	# x1.5 multiplier) for a NEW BEST — a tie would correctly show none
	# (Stage 2 refinement).
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(controller.perfect_count, 3, "flow: 3 Perfects counted this run")
	_place_at(controller, controller.top_platform.position.x + 2000.0)
	controller.drop_active_platform()
	check_eq(main.state, 1, "flow: state is GAME_OVER after the miss")
	await create_timer(1.0).timeout
	check_eq(menus.current_screen(), "results", "flow: results screen shows after the delay")
	check(menus._results_score.text.contains("875"), "flow: results show the final score 875")
	check(menus._results_perfects.text.contains("3"), "flow: results show 3 Perfect placements")
	check(menus._results_new_best.visible, "flow: results celebrate the new personal best")
	check(menus._results_rank.text.contains("#1"), "flow: results show the leaderboard rank #1")
	check_eq(hud._gameplay_visible, false, "flow: HUD is hidden behind the results screen")
	var lb: Leaderboard = Leaderboard.load_leaderboard()
	check_eq(lb.entries.size(), 1, "flow: the run was recorded in the leaderboard")
	check_eq(int(lb.top()[0]["score"]), 875, "flow: the leaderboard holds the 875 run")
	check_eq(int(lb.top()[0]["height"]), 3, "flow: the leaderboard holds height 3")

	# PLAY AGAIN is immediate — no confirmation dialog.
	menus.play_again_requested.emit()
	check_eq(main.state, 0, "flow: PLAY AGAIN restarts immediately")
	check_eq(controller.height, 0, "flow: PLAY AGAIN starts a fresh tower")
	check_eq(menus.is_confirm_visible(), false, "flow: no confirm dialog on PLAY AGAIN")

	# Main Menu from a live run asks first, then lands on the menu.
	menus.main_menu_requested.emit()
	check(menus.is_confirm_visible(), "flow: Main Menu during a run shows the abandon dialog")
	menus.confirm_accepted.emit()
	check_eq(main.state, 2, "flow: confirmed Main Menu returns to MENU")
	check(menus._menu_screen.visible, "flow: menu screen is visible again")
	check_eq(hud._gameplay_visible, false, "flow: HUD is hidden on the menu again")
	check_eq(main.get_node("World").visible, false, "flow: tower is hidden behind the menu again")

	# Leaderboard screen from the menu lists the run and highlights it.
	menus.show_leaderboard(Leaderboard.load_leaderboard().top(), Leaderboard.load_leaderboard().best_index(), "menu")
	check_eq(menus.current_screen(), "leaderboard", "flow: leaderboard screen opens from the menu")
	check_eq(menus._lb_rows.get_child_count(), 1, "flow: leaderboard lists the one recorded run")
	check((menus._lb_rows.get_child(0) as Label).text.contains("875"), "flow: leaderboard row shows the 875 run")
	check((menus._lb_rows.get_child(0) as Label).text.contains("BEST"), "flow: the personal-best row is highlighted")

	main.queue_free()
	DirAccess.remove_absolute(GameConfig.LEADERBOARD_PATH)
	SaveManager.save_best(0, 0, 0)
	SaveManager.save_progress(true)
	return true


# ================================================================ Stage 6
# Audio: every cue is synthesised in code (AudioManager). The tests
# pin the synthesis (stream shapes, durations, no clipping), the
# volume/mute mapping onto real player volumes, each cue firing for
# the right event through the real Main wiring, and pause/resume
# leaving the audio state intact.

func _audio_peak(stream: AudioStreamWAV) -> int:
	var peak := 0
	var d: PackedByteArray = stream.data
	for i in range(0, d.size(), 2):
		var v: int = absi(d.decode_s16(i))
		if v > peak:
			peak = v
	return peak


func _audio_nonzero_samples(stream: AudioStreamWAV) -> int:
	var count := 0
	var d: PackedByteArray = stream.data
	for i in range(0, d.size(), 2):
		if d.decode_s16(i) != 0:
			count += 1
	return count


func test_audio_synthesis() -> bool:
	var am := AudioManager.new()
	root.add_child(am)
	await process_frame
	# _ready runs on the next frame; the streams generate lazily, so
	# force the music generation here and measure it.
	var t0: int = Time.get_ticks_msec()
	var music: AudioStreamWAV = am._music_stream()
	var gen_ms: int = Time.get_ticks_msec() - t0
	check(gen_ms < 5000, "audio: music generation takes %d ms (< 5 s, one-time on first PLAY)" % gen_ms)
	check_eq(music.mix_rate, GameConfig.AUDIO_MIX_RATE, "audio: music mix rate is the configured 22050 Hz")
	check_eq(music.format, AudioStreamWAV.FORMAT_16_BITS, "audio: music is 16-bit PCM")
	check_eq(music.loop_mode, AudioStreamWAV.LOOP_FORWARD, "audio: music loops forward")
	var expected_n: int = int(GameConfig.AUDIO_MIX_RATE * GameConfig.AUDIO_MUSIC_BARS * 4.0 * 60.0 / GameConfig.AUDIO_MUSIC_BPM)
	check_eq(music.data.size() / 2, expected_n, "audio: music is exactly 8 bars at 132 BPM (%d samples)" % expected_n)
	check_eq(music.loop_end, expected_n, "audio: music loop end is the last sample (seamless bar-boundary loop)")
	var dur: float = float(music.data.size() / 2) / GameConfig.AUDIO_MIX_RATE
	check(absf(dur - 14.545) < 0.01, "audio: music lasts %.3f s (8 bars at 132 BPM)" % dur)
	var peak: int = _audio_peak(music)
	check(peak > 10000, "audio: music is not silent (peak %d)" % peak)
	check(peak < 32000, "audio: music never clips (peak %d < 32000)" % peak)
	# The loop fades in from silence and out to (near) silence at the seam.
	check_eq(music.data.decode_s16(0), 0, "audio: music starts at zero (loop fade-in)")
	check(absi(music.data.decode_s16(music.data.size() - 2)) <= 2, "audio: music ends at (near) zero (loop fade-out)")
	# Every SFX stream exists, is 16-bit mono at the mix rate, is
	# non-silent, and has its designed duration. (Combo is per-streak,
	# so its duration is checked separately below.)
	var sfx_expect: Dictionary = {
		"place": 0.10, "perfect": 0.55, "golden": 0.42,
		"speed-sweep": 0.18, "slowmo": 0.40, "width": 0.22, "fall": 0.45,
		"collapse-low": 1.0, "fanfare": 1.08,
	}
	# Generate each cue's streams through the real play_* path (the
	# cache keys differ from the cue names for combo, which is per
	# streak, so those are checked separately below).
	am.apply_settings(SettingsManager.new())
	am.play_place()
	am.play_perfect()
	am.play_golden()
	am.play_speed()
	am.play_slow_mo()
	am.play_width_boost()
	am.play_fall()
	am.play_collapse()
	am.play_fanfare()
	for key in sfx_expect.keys():
		var stream: AudioStreamWAV = am._cache.get(key, null)
		check(stream != null, "audio: SFX stream '%s' was generated" % key)
		if stream == null:
			continue
		check_eq(stream.mix_rate, GameConfig.AUDIO_MIX_RATE, "audio: '%s' mix rate" % key)
		check_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS, "audio: '%s' is 16-bit PCM" % key)
		check_eq(stream.stereo, false, "audio: '%s' is mono" % key)
		var d: float = float(stream.data.size() / 2) / GameConfig.AUDIO_MIX_RATE
		check(absf(d - float(sfx_expect[key])) < 0.02, "audio: '%s' lasts %.2f s (expected %.2f)" % [key, d, float(sfx_expect[key])])
		check(_audio_nonzero_samples(stream) > 100, "audio: '%s' is not silent" % key)
		check(_audio_peak(stream) <= 32767, "audio: '%s' peak within 16-bit range" % key)
	# The cues are distinguishable: different lengths and different
	# bytes (a Perfect must never sound like a normal placement, a
	# Golden never like a Speed platform, Slow Motion never like a
	# Width Boost, and the collapse is the longest cue in the game).
	var place: AudioStreamWAV = am._cache["place"]
	var perfect: AudioStreamWAV = am._cache["perfect"]
	var golden: AudioStreamWAV = am._cache["golden"]
	var speed: AudioStreamWAV = am._cache["speed-sweep"]
	var slowmo: AudioStreamWAV = am._cache["slowmo"]
	var width: AudioStreamWAV = am._cache["width"]
	var collapse: AudioStreamWAV = am._cache["collapse-noise"]
	check(place.data != perfect.data, "audio: Perfect chime differs from the place thock")
	check(golden.data != speed.data, "audio: Golden sparkle differs from the Speed sweep")
	check(slowmo.data != width.data, "audio: Slow Motion differs from Width Boost")
	check(collapse.data.size() > perfect.data.size(), "audio: collapse is longer than a Perfect chime")
	# Combo pitch rises with the streak: streak 8 is higher than
	# streak 3 (different cached streams, same shape, higher content).
	am.play_combo(3)
	am.play_combo(8)
	var combo3: AudioStreamWAV = am._cache["combo-3"]
	var combo8: AudioStreamWAV = am._cache["combo-8"]
	check(combo3 != null and combo8 != null, "audio: combo streams exist per streak")
	check(combo3.data != combo8.data, "audio: combo at streak 8 differs from streak 3 (pitch rises)")
	var combo_dur: float = float(combo3.data.size() / 2) / GameConfig.AUDIO_MIX_RATE
	check(absf(combo_dur - 0.42) < 0.02, "audio: combo run lasts %.2f s (expected 0.42)" % combo_dur)
	am.queue_free()
	return true


func test_audio_volumes() -> bool:
	var am := AudioManager.new()
	root.add_child(am)
	await process_frame
	var s := SettingsManager.new()
	# Defaults 80/80: music sits 8 dB under the SFX.
	s.set_music_volume(80)
	s.set_sfx_volume(80)
	am.apply_settings(s)
	check(absf(am.music_db - (-9.94)) < 0.05, "audio-vol: music 80%% -> %.2f dB (expected -9.94)" % am.music_db)
	check(absf(am.sfx_db - (-1.94)) < 0.05, "audio-vol: SFX 80%% -> %.2f dB (expected -1.94)" % am.sfx_db)
	check(absf(am._music_player.volume_db - am.music_db) < 0.001, "audio-vol: music player volume follows the applied value")
	check(absf(am._players[0].volume_db - am.sfx_db) < 0.001, "audio-vol: SFX pool volume follows the applied value")
	# Full volume: music -8 dB (base), SFX 0 dB.
	s.set_music_volume(100)
	s.set_sfx_volume(100)
	am.apply_settings(s)
	check_eq(am.music_db, -8.0, "audio-vol: music 100%% -> -8 dB (base offset)")
	check_eq(am.sfx_db, 0.0, "audio-vol: SFX 100%% -> 0 dB")
	# Half volume: -6.02 dB each side of the base.
	s.set_music_volume(50)
	s.set_sfx_volume(50)
	am.apply_settings(s)
	check(absf(am.music_db - (-14.02)) < 0.05, "audio-vol: music 50%% -> %.2f dB (expected -14.02)" % am.music_db)
	check(absf(am.sfx_db - (-6.02)) < 0.05, "audio-vol: SFX 50%% -> %.2f dB (expected -6.02)" % am.sfx_db)
	# Zero and mute are both exactly silence (-80 dB), on each bus
	# independently.
	s.set_music_volume(0)
	am.apply_settings(s)
	check_eq(am.music_db, -80.0, "audio-vol: music 0 -> -80 dB (silent)")
	check(absf(am.sfx_db - (-6.02)) < 0.05, "audio-vol: SFX stays -6.02 dB while music is 0")
	s.set_music_volume(80)
	s.sfx_muted = true
	am.apply_settings(s)
	check_eq(am.sfx_db, -80.0, "audio-vol: muted SFX -> -80 dB (silent)")
	check(absf(am.music_db - (-9.94)) < 0.05, "audio-vol: music stays -9.94 dB while SFX is muted")
	s.sfx_muted = false
	s.music_muted = true
	am.apply_settings(s)
	check_eq(am.music_db, -80.0, "audio-vol: muted music -> -80 dB (silent)")
	# The settings screen writes through to the real buses live:
	# moving a slider or a mute toggle changes the applied dB at once.
	var main_scene: PackedScene = load("res://main.tscn")
	var main: Node2D = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var menus: Menus = main.get_node("Menus")
	var audio: AudioManager = main.get_node("AudioManager")
	menus.show_settings()
	menus._music_slider.value = 45.0
	check(absf(audio.music_db - (-14.94)) < 0.05, "audio-vol: music slider 45%% -> %.2f dB live (expected -14.94)" % audio.music_db)
	check_eq(main.settings.music_volume, 45, "audio-vol: slider 45%% also stored in settings")
	menus._sfx_slider.value = 65.0
	check(absf(audio.sfx_db - (-3.74)) < 0.05, "audio-vol: SFX slider 65%% -> %.2f dB live (expected -3.74)" % audio.sfx_db)
	menus._music_mute.button_pressed = true
	check_eq(audio.music_db, -80.0, "audio-vol: music mute toggle silences the music bus live")
	menus._music_mute.button_pressed = false
	check(absf(audio.music_db - (-14.94)) < 0.05, "audio-vol: unmuting restores the 45%% music level live")
	main.queue_free()
	am.queue_free()
	DirAccess.remove_absolute(GameConfig.SETTINGS_PATH)
	return true


func test_audio_cues() -> bool:
	var am := AudioManager.new()
	root.add_child(am)
	await process_frame
	am.apply_settings(SettingsManager.new())
	# Each play_* fires its own cue, in order, and assigns a real
	# stream to a pool player that is then playing.
	var cues: Array = [
		["place", func() -> void: am.play_place()],
		["perfect", func() -> void: am.play_perfect()],
		["combo", func() -> void: am.play_combo(5)],
		["golden", func() -> void: am.play_golden()],
		["speed", func() -> void: am.play_speed()],
		["slow_mo", func() -> void: am.play_slow_mo()],
		["width_boost", func() -> void: am.play_width_boost()],
		["fall", func() -> void: am.play_fall()],
		["collapse", func() -> void: am.play_collapse()],
		["fanfare", func() -> void: am.play_fanfare()],
	]
	for c in cues:
		am.cue_log.clear()
		(c[1] as Callable).call()
		check_eq(am.last_cue, String(c[0]), "audio-cue: %s logs its own cue" % String(c[0]))
		check_eq(am.cue_log, [String(c[0])], "audio-cue: %s is the only cue logged" % String(c[0]))
		var any_playing := false
		for p in am._players:
			if p.playing:
				any_playing = true
		check(any_playing, "audio-cue: %s is actually playing on a pool player" % String(c[0]))
	# Muted SFX still logs the cue (the event fired) but plays nothing:
	# stop every pool player first so no earlier cue can mask it, then
	# the muted play must leave all players silent.
	var s := SettingsManager.new()
	s.sfx_muted = true
	am.apply_settings(s)
	for p in am._players:
		p.stop()
	am.cue_log.clear()
	am.play_place()
	check_eq(am.last_cue, "place", "audio-cue: a muted place still logs its cue")
	var any_playing2 := false
	for p in am._players:
		if p.playing:
			any_playing2 = true
	check(not any_playing2, "audio-cue: a muted place plays nothing (silence, not a quiet play)")
	am.queue_free()
	return true


# --- Full Main wiring: every gameplay event fires the right cue ---
func test_audio_main_wiring() -> bool:
	SaveManager.save_best(0, 0, 0)
	DirAccess.remove_absolute(GameConfig.LEADERBOARD_PATH)
	var main_scene: PackedScene = load("res://main.tscn")
	var main: Node2D = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var controller: StackController = main.get_node("World/StackController")
	var audio: AudioManager = main.get_node("AudioManager")
	# Nothing plays before a gesture: the menu boots silent.
	check(not audio.is_music_playing(), "audio-wire: no music before PLAY (menu boots silent)")
	check_eq(audio.cue_log.size(), 0, "audio-wire: no cue logged before PLAY")
	# PLAY is the gesture: music starts, idempotently.
	main.start_game(false)
	check(audio.is_music_playing(), "audio-wire: music starts on PLAY")
	check(audio._music_player.playing, "audio-wire: music player is playing after PLAY")
	check_eq(audio._music_player.stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "audio-wire: the music stream loops")
	main.start_game(false)
	check(audio.is_music_playing(), "audio-wire: a second start does not stop the music")
	# Deterministic spawns for the forcing below: specials off until
	# the pity is set up, so no random Golden/Speed can appear early.
	controller.specials_enabled = false
	# 8 Perfects: chime each time, combo run from streak 3, Width
	# Boost earned at streak 5, Slow Motion at streak 8.
	for i in range(8):
		_place_at(controller, controller.top_platform.position.x)
		controller.drop_active_platform()
	check_eq(controller.combo_streak, 8, "audio-wire: streak 8 after 8 perfects")
	check_eq(controller.powerups.width_count, 1, "audio-wire: Width Boost x1 earned at streak 5")
	check_eq(controller.powerups.slow_mo_count, 1, "audio-wire: Slow Motion x1 earned at streak 8")
	var perfects: int = audio.cue_log.count("perfect")
	check_eq(perfects, 8, "audio-wire: 8 Perfect chimes logged for 8 perfects")
	check_eq(audio.cue_log.count("combo"), 6, "audio-wire: combo runs logged from streak 3 to 8 (6 runs)")
	check(audio._cache.has("combo-3"), "audio-wire: combo-3 stream generated")
	check(audio._cache.has("combo-8"), "audio-wire: combo-8 stream generated")
	check(audio._cache["combo-3"].data != audio._cache["combo-8"].data, "audio-wire: combo-8 sounds higher than combo-3")
	# GOOD (offset +30): low thock + falling-fragment whistle.
	_place_at(controller, controller.top_platform.position.x + 30.0)
	controller.drop_active_platform()
	check_eq(audio.cue_log[audio.cue_log.size() - 2], "place", "audio-wire: GOOD plays the place thock")
	check_eq(audio.cue_log[audio.cue_log.size() - 1], "fall", "audio-wire: GOOD cut plays the falling-fragment sound")
	check_eq(controller.last_cut_count, 1, "audio-wire: the GOOD cut exactly one overhang piece")
	check_eq(controller.top_platform.width, 250.0, "audio-wire: tower narrowed 280 -> 250 for the Width Boost test")
	# Power-up activations: Width Boost (tower is narrowed, so the
	# charge is accepted) then Slow Motion.
	check(controller.activate_width_boost(), "audio-wire: Width Boost activates on the narrowed tower")
	check_eq(audio.last_cue, "width_boost", "audio-wire: Width Boost plays its own sound")
	check_eq(controller.powerups.width_count, 0, "audio-wire: Width Boost charge spent")
	check(controller.activate_slow_mo(), "audio-wire: Slow Motion activates")
	check_eq(audio.last_cue, "slow_mo", "audio-wire: Slow Motion plays its own sound")
	check_eq(controller.powerups.slow_mo_count, 0, "audio-wire: Slow Motion charge spent")
	# Golden Bonus, forced via the pity (height 9, _pity_next_golden
	# flips false -> true, so the forced spawn is Golden).
	controller.specials_enabled = true
	controller._eligible_since_special = 10
	controller._pity_next_golden = false
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(controller.active_platform.kind, StackMath.Special.GOLDEN, "audio-wire: the pity spawned a Golden platform")
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(audio.last_cue, "golden", "audio-wire: landing the Golden plays the sparkle")
	check_eq(controller.last_placed_bonus, 500, "audio-wire: Golden bonus is +500")
	# Speed Platform, forced the same way (height 11, pity flips true
	# -> false, so the forced spawn is Speed). One ordinary placement
	# first, because two specials can never spawn in a row.
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(controller.active_platform.kind, StackMath.Special.NONE, "audio-wire: the platform after a Golden is ordinary")
	controller._eligible_since_special = 10
	controller._pity_next_golden = true
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(controller.active_platform.kind, StackMath.Special.SPEED, "audio-wire: the pity spawned a Speed platform")
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(audio.last_cue, "speed", "audio-wire: landing the Speed platform plays the whoosh")
	check_eq(controller.last_placed_bonus, 200, "audio-wire: Speed bonus is +200")
	# Complete miss: the collapse sound, then the results panel plays
	# the personal-best fanfare (this run beats the saved best of 0).
	_place_at(controller, controller.top_platform.position.x + 2000.0)
	controller.drop_active_platform()
	check_eq(main.state, 1, "audio-wire: the miss ends the run (GAME_OVER)")
	check_eq(audio.last_cue, "collapse", "audio-wire: the miss plays the collapse sound")
	main._game_over_panel_delay = 0.0
	await process_frame
	await process_frame
	check(audio.cue_log.has("fanfare"), "audio-wire: the results panel plays the new-best fanfare")
	check_eq(audio.cue_log[audio.cue_log.size() - 1], "fanfare", "audio-wire: fanfare is the last cue (after the collapse)")
	check(audio.is_music_playing(), "audio-wire: music keeps playing over the results screen")
	main.queue_free()
	DirAccess.remove_absolute(GameConfig.LEADERBOARD_PATH)
	SaveManager.save_best(0, 0, 0)
	SaveManager.save_progress(true)
	return true


# --- Pause must not break audio state ---
func test_audio_pause() -> bool:
	SaveManager.save_best(0, 0, 0)
	var main_scene: PackedScene = load("res://main.tscn")
	var main: Node2D = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var controller: StackController = main.get_node("World/StackController")
	var menus: Menus = main.get_node("Menus")
	var audio: AudioManager = main.get_node("AudioManager")
	main.start_game(false)
	check(audio.is_music_playing(), "audio-pause: music playing before the pause")
	# Pause freezes the music stream (not just the tree).
	main.pause_game()
	check_eq(main.state, 3, "audio-pause: state is PAUSED")
	check(not audio.is_music_playing(), "audio-pause: music reports not playing while paused")
	check(audio._music_player.stream_paused, "audio-pause: music stream is paused")
	# Resume restores it, and the next drop still sounds.
	main.resume_game()
	check(audio.is_music_playing(), "audio-pause: music resumes after Resume")
	check(not audio._music_player.stream_paused, "audio-pause: music stream is unpaused after Resume")
	_place_at(controller, controller.top_platform.position.x)
	controller.drop_active_platform()
	check_eq(audio.last_cue, "perfect", "audio-pause: a Perfect after resume still plays its chime")
	# Abandon dialog from the HUD pauses the music too; Cancel brings
	# it back (the run and the track both continue).
	menus.restart_requested.emit()
	check(menus.is_confirm_visible(), "audio-pause: RESTART during a run shows the abandon dialog")
	check(audio._music_player.stream_paused, "audio-pause: music pauses behind the abandon dialog")
	menus.confirm_cancelled.emit()
	check(not menus.is_confirm_visible(), "audio-pause: Cancel dismisses the dialog")
	check(not audio._music_player.stream_paused, "audio-pause: music resumes after the dialog is cancelled")
	check_eq(main.state, 0, "audio-pause: state is PLAYING again after the cancel")
	# Same dialog from the pause menu: music stays paused (it already
	# was), Cancel leaves it paused, Resume restores it.
	main.pause_game()
	check(audio._music_player.stream_paused, "audio-pause: music paused in the pause menu")
	menus.restart_requested.emit()
	check(menus.is_confirm_visible(), "audio-pause: RESTART from the pause menu shows the dialog")
	menus.confirm_cancelled.emit()
	check(audio._music_player.stream_paused, "audio-pause: music stays paused after cancelling from the pause menu")
	main.resume_game()
	check(audio.is_music_playing(), "audio-pause: music resumes after Resume from the pause menu")
	# Settings still apply while the run is live (the screen path is
	# the menu one, but the bus mapping itself must hold mid-run).
	menus.show_settings()
	menus._sfx_slider.value = 30.0
	check(absf(audio.sfx_db - (-10.46)) < 0.05, "audio-pause: SFX slider 30%% mid-run -> %.2f dB (expected -10.46)" % audio.sfx_db)
	main.queue_free()
	DirAccess.remove_absolute(GameConfig.SETTINGS_PATH)
	SaveManager.save_best(0, 0, 0)
	SaveManager.save_progress(true)
	return true


# --- 13 Dec cosmetic fixes: power-up label contrast + leaderboard glyph ---
func test_dec13_cosmetic_fixes() -> bool:
	var hud := Hud.new()
	root.add_child(hud)
	await process_frame
	for btn in [hud._slow_mo_button, hud._width_button]:
		check(btn != null and btn.text != "", "dec13: power-up button has a label (%s)" % (btn.text if btn != null else "null"))
		check(btn.disabled, "dec13: %s disabled at 0 charges" % btn.text)
		var col: Color = btn.get_theme_color("font_disabled_color")
		check(col.get_luminance() > 0.75, "dec13: %s disabled label is bright (luminance %.2f)" % [btn.text, col.get_luminance()])
	hud.queue_free()
	var src := FileAccess.get_file_as_string("res://scripts/menus.gd")
	check(src.contains("* BEST"), "dec13: leaderboard BEST marker uses supported * glyph")
	check(not src.contains(char(0x2605)), "dec13: no unsupported star glyph in menus.gd")
	return true
