class_name SaveManager
extends RefCounted

## Stage 2 persistence: personal best (score + height) AND best combo
## (all-time longest Perfect streak). The full Top 10 leaderboard is a
## Stage 5 feature. JSON in user:// works in the web export (browser
## local storage) and survives page refreshes. Missing or corrupt data
## falls back to zeros instead of crashing. Old saves without the
## best_combo key load it as 0, so the format extends cleanly.

static func load_best() -> Dictionary:
	var data: Dictionary = {"best_score": 0, "best_height": 0, "best_combo": 0}
	if not FileAccess.file_exists(GameConfig.SAVE_PATH):
		return data
	var f := FileAccess.open(GameConfig.SAVE_PATH, FileAccess.READ)
	if f == null:
		return data
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		var d: Dictionary = parsed
		data["best_score"] = int(d.get("best_score", 0))
		data["best_height"] = int(d.get("best_height", 0))
		data["best_combo"] = int(d.get("best_combo", 0))
	return data


static func save_best(best_score: int, best_height: int, best_combo: int = 0) -> void:
	var f := FileAccess.open(GameConfig.SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"best_score": best_score, "best_height": best_height, "best_combo": best_combo}))


## Stage 5: tutorial progress. Old saves (no progress file) count as
## not-seen, so a returning player from Stages 1-4 gets the tutorial
## once. Corrupt data falls back to not-seen, never crashes.
static func load_progress() -> Dictionary:
	var data: Dictionary = {"tutorial_seen": false}
	if not FileAccess.file_exists(GameConfig.PROGRESS_PATH):
		return data
	var f := FileAccess.open(GameConfig.PROGRESS_PATH, FileAccess.READ)
	if f == null:
		return data
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		data["tutorial_seen"] = bool((parsed as Dictionary).get("tutorial_seen", false))
	return data


static func save_progress(tutorial_seen: bool) -> void:
	var f := FileAccess.open(GameConfig.PROGRESS_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"tutorial_seen": tutorial_seen}))
