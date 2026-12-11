class_name Leaderboard
extends RefCounted

## Stage 5 local Top 10 leaderboard. Pure logic, directly unit-testable
## headlessly. Entries are Dictionaries {"score": int, "height": int},
## sorted descending by score (ties: higher height first, then earlier
## entry first — stable, so duplicates are handled consistently).
##
## Rules (brief §19):
## - Max 10 entries; a lower score never overwrites a better one (it
##   simply does not make the cut when the list is full).
## - A 0-score run is never recorded.
## - Missing or corrupt stored data falls back to an empty list.
## - Local only: no accounts, no online claims anywhere.
## - The personal best is the first entry with the highest score.

var entries: Array[Dictionary] = []


## Add a run. Returns the rank index (0-based) the run landed at, or -1
## if it did not make the Top 10 (or the score is 0). The list stays
## sorted and capped at 10.
func add(score: int, height: int) -> int:
	if score <= 0:
		return -1
	var entry: Dictionary = {"score": score, "height": height}
	var idx: int = 0
	while idx < entries.size():
		var e: Dictionary = entries[idx]
		if score > int(e["score"]):
			break
		if score == int(e["score"]) and height > int(e["height"]):
			break
		idx += 1
	entries.insert(idx, entry)
	if entries.size() > GameConfig.LEADERBOARD_MAX:
		entries.resize(GameConfig.LEADERBOARD_MAX)
	if idx >= GameConfig.LEADERBOARD_MAX:
		return -1
	return idx


## Index of the personal-best entry (highest score, first on ties),
## or -1 when the list is empty.
func best_index() -> int:
	if entries.is_empty():
		return -1
	var best: int = 0
	for i in range(1, entries.size()):
		if int(entries[i]["score"]) > int(entries[best]["score"]):
			best = i
	return best


func top() -> Array[Dictionary]:
	return entries.duplicate()


func clear() -> void:
	entries.clear()


static func load_leaderboard() -> Leaderboard:
	var lb := Leaderboard.new()
	if not FileAccess.file_exists(GameConfig.LEADERBOARD_PATH):
		return lb
	var f := FileAccess.open(GameConfig.LEADERBOARD_PATH, FileAccess.READ)
	if f == null:
		return lb
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Array:
		for item in parsed:
			if item is Dictionary:
				var d: Dictionary = item
				var score: int = int(d.get("score", 0))
				var height: int = int(d.get("height", 0))
				if score > 0:
					lb.entries.append({"score": score, "height": height})
		# Re-sort defensively: a hand-edited file may not be sorted.
		lb.entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["score"]) != int(b["score"]):
				return int(a["score"]) > int(b["score"])
			return int(a["height"]) > int(b["height"])
		)
		if lb.entries.size() > GameConfig.LEADERBOARD_MAX:
			lb.entries.resize(GameConfig.LEADERBOARD_MAX)
	return lb


func save() -> void:
	var f := FileAccess.open(GameConfig.LEADERBOARD_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(entries))
