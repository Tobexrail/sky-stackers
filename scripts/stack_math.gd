class_name StackMath
extends RefCounted

## Pure placement math for SKY STACKERS. No nodes, no state, no side effects —
## every function here is directly unit-testable headlessly (see
## tests/test_sky_stackers.gd). All coordinates are world coordinates;
## Rect2s use position = top-left corner, size = (width, height).

enum Grade { PERFECT, GOOD, NORMAL, MISS }

## Stage 3 special platforms. A special is a normal placement with a
## bonus — same grading, same cuts, same combo rules — so the decision
## below only picks WHICH platform spawns next, never how it lands.
enum Special { NONE, GOLDEN, SPEED }


## Decide which special platform (if any) spawns next. Pure and
## testable: `roll` is the caller's 0..1 random draw.
##   - Never before height 6 (Golden) / 8 (Speed): the early game stays pure.
##   - Never on a tower narrower than 60 px: a fast platform on a
##     sliver would be luck, not skill.
##   - Never when the previous platform was special: no back-to-back.
##   - Roll < 0.075 -> Golden; 0.075..0.15 -> Speed (height >= 8 only).
## The "pity" guarantee (force a special after 10 eligible spawns
## without one) lives in StackController, not here, because it needs
## run state; this function is the per-spawn roll only.
static func decide_special(height: int, width: float, last_special: bool, roll: float) -> int:
	if last_special:
		return Special.NONE
	if height < GameConfig.GOLDEN_MIN_HEIGHT:
		return Special.NONE
	if width < GameConfig.SPECIAL_MIN_TOWER_WIDTH:
		return Special.NONE
	if roll < GameConfig.SPECIAL_GOLDEN_ROLL:
		return Special.GOLDEN
	if height >= GameConfig.SPEED_MIN_HEIGHT and roll < GameConfig.SPECIAL_SPEED_ROLL:
		return Special.SPEED
	return Special.NONE


## Flat bonus paid on top of a placement's points when the placed
## platform was special. Deliberately NOT multiplied by the combo.
static func special_bonus(kind: int) -> int:
	match kind:
		Special.GOLDEN:
			return GameConfig.GOLDEN_BONUS
		Special.SPEED:
			return GameConfig.SPEED_BONUS
		_:
			return 0


## Grade from the horizontal offset between the moving platform's centre
## and the centre of the platform below it. Tolerances scale with the
## platform below's width (see GameConfig): wide towers grade exactly as
## in Stage 1 (10/36 px); narrow towers get tighter bands so a grade
## stays meaningful instead of every surviving placement being GOOD or
## PERFECT. Offset beyond GOOD is NORMAL as long as there is any overlap
## at all; a zero/negative overlap is a MISS and is decided in
## compute_placement(), not here.
static func grade_for_offset(offset: float, base_width: float) -> int:
	var a: float = absf(offset)
	if a <= perfect_tolerance(base_width):
		return Grade.PERFECT
	if a <= good_tolerance(base_width):
		return Grade.GOOD
	return Grade.NORMAL


## Perfect tolerance for a base of this width: width * 0.25, clamped to
## [5, 10] px. The 5 px floor keeps a Perfect reachable by timing.
static func perfect_tolerance(base_width: float) -> float:
	return clampf(
		base_width * GameConfig.PERFECT_WIDTH_FRACTION,
		GameConfig.PERFECT_TOLERANCE_MIN_PX,
		GameConfig.PERFECT_TOLERANCE_MAX_PX
	)


## Good tolerance for a base of this width: width * 0.5, clamped to
## [10, 36] px.
static func good_tolerance(base_width: float) -> float:
	return clampf(
		base_width * GameConfig.GOOD_WIDTH_FRACTION,
		GameConfig.GOOD_TOLERANCE_MIN_PX,
		GameConfig.GOOD_TOLERANCE_MAX_PX
	)


static func grade_name(grade: int) -> String:
	match grade:
		Grade.PERFECT:
			return "PERFECT!"
		Grade.GOOD:
			return "GOOD"
		Grade.NORMAL:
			return "OK"
		_:
			return "MISS"


## Distinct feedback colour per grade (floating text + platform flash).
static func grade_color(grade: int) -> Color:
	match grade:
		Grade.PERFECT:
			return GameConfig.GRADE_PERFECT_COLOR
		Grade.GOOD:
			return GameConfig.GRADE_GOOD_COLOR
		Grade.NORMAL:
			return GameConfig.GRADE_NORMAL_COLOR
		_:
			return GameConfig.TEXT_COLOR


## Combo multiplier for a Perfect streak (brief §4, exact tiers).
## `streak` is the streak AFTER the placement that just landed (1 for the
## first consecutive Perfect). Streak 0 (no active combo) pays x1.
static func combo_multiplier_for_streak(streak: int) -> float:
	if streak >= GameConfig.COMBO_TIER_X4_MIN:
		return GameConfig.COMBO_MULT_X4
	if streak >= GameConfig.COMBO_TIER_X3_MIN:
		return GameConfig.COMBO_MULT_X3
	if streak >= GameConfig.COMBO_TIER_X2_MIN:
		return GameConfig.COMBO_MULT_X2
	if streak >= GameConfig.COMBO_TIER_X15_MIN:
		return GameConfig.COMBO_MULT_X15
	return GameConfig.COMBO_MULT_X1


## Points for a Perfect placement at this streak (after incrementing).
## All products are whole numbers: 250 x 1.5 = 375, 250 x 2 = 500,
## 250 x 3 = 750, 250 x 4 = 1000.
static func points_for_perfect(streak: int) -> int:
	return int(round(float(GameConfig.SCORE_PERFECT) * combo_multiplier_for_streak(streak)))


## Display form of a multiplier: whole numbers print without the
## decimal ("x2", not "x2.0"); 1.5 prints as "1.5". (GDScript's str()
## on a float keeps the ".0".)
static func format_multiplier(m: float) -> String:
	if m == float(int(m)):
		return str(int(m))
	return str(m)


## Points for a grade (flat base points — Good/Normal always pay these and
## reset the combo; a Perfect's points come from points_for_perfect).
static func points_for_grade(grade: int) -> int:
	match grade:
		Grade.PERFECT:
			return GameConfig.SCORE_PERFECT
		Grade.GOOD:
			return GameConfig.SCORE_GOOD
		Grade.NORMAL:
			return GameConfig.SCORE_NORMAL
		_:
			return 0


## Compute the outcome of dropping `moving` onto `base`.
##
## Returns a Dictionary:
##   "missed": bool — true when the overlap width is <= 0 (complete miss).
##   "grade": int (StackMath.Grade) — MISS when missed.
##   "survivor": Rect2 — the part of the moving platform that stays on the
##     tower. For a PERFECT placement this is the FULL moving rect re-centred
##     on the base (classic Stack rule: a perfect snap keeps its full width
##     and nothing is cut). Otherwise it is the exact overlap interval.
##   "cuts": Array[Rect2] — the overhanging section(s) to animate falling.
##     Empty for PERFECT. One rect for a one-side overhang, two when the
##     moving platform is wider than the base and overhangs both sides.
##
## LANDING GEOMETRY (refinement, 7 Dec playtest): the survivor's y is
## calculated from the platform BELOW it, not from the moving platform's
## travel height. The survivor's bottom edge sits exactly on the base's top
## edge (survivor.end.y == base.position.y, gap == 0), so consecutive
## placed platforms physically touch and the tower reads as one connected
## stack. The moving platform's travel height (PLATFORM_GAP above the
## tower) is a spawn/travel matter only — it never leaks into the final
## placement position. The cuts start at the same landed y as the survivor,
## so they visibly detach from the placed platform and fall away from it.
static func compute_placement(moving: Rect2, base: Rect2) -> Dictionary:
	var overlap_left: float = maxf(moving.position.x, base.position.x)
	var overlap_right: float = minf(moving.end.x, base.end.x)
	var overlap_w: float = overlap_right - overlap_left
	if overlap_w <= 0.0:
		return {"missed": true, "grade": Grade.MISS, "survivor": Rect2(), "cuts": []}

	var offset: float = moving.get_center().x - base.get_center().x
	var grade: int = grade_for_offset(offset, base.size.x)

	# Landed top-left y: survivor bottom edge == base top edge.
	var landed_y: float = base.position.y - moving.size.y

	if grade == Grade.PERFECT:
		var snapped := Rect2(
			base.get_center().x - moving.size.x * 0.5,
			landed_y,
			moving.size.x,
			moving.size.y
		)
		return {"missed": false, "grade": grade, "survivor": snapped, "cuts": []}

	var survivor := Rect2(overlap_left, landed_y, overlap_w, moving.size.y)
	var cuts: Array[Rect2] = []
	if moving.position.x < overlap_left:
		cuts.append(Rect2(moving.position.x, landed_y, overlap_left - moving.position.x, moving.size.y))
	if moving.end.x > overlap_right:
		cuts.append(Rect2(overlap_right, landed_y, moving.end.x - overlap_right, moving.size.y))
	return {"missed": false, "grade": grade, "survivor": survivor, "cuts": cuts}
