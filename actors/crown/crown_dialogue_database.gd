class_name CrownDialogueDatabase
extends Resource
## Authored speech and deterministic history/boss-settlement selection. No global run reads.
const ALL_CLEARED_KEY := "floor5"
const BOSS_DEFEAT_KEYS := {
	"sloth": "defeated_sloth",
	"fear": "defeated_fear",
	"wrath": "defeated_wrath",
	"sorrow": "defeated_sorrow",
}
const LEGACY_FLOOR_KEYS := {
	2: "defeated_fear",
	3: "defeated_wrath",
	4: "defeated_sorrow",
	5: ALL_CLEARED_KEY,
}
@export var lines: Dictionary = {}
func history_key(run_count: int, last_depth: int, cause: String) -> String:
	var abyss := cause.to_lower().contains("abyss") or cause.to_lower().contains("fall") or cause.contains("深渊") or cause == "environment"
	if run_count <= 1:
		return "first"
	if last_depth >= 3:
		return "deep_abyss" if abyss else "deep"
	if run_count <= 4:
		return "early_abyss" if abyss else "early"
	return "veteran_abyss" if abyss else "veteran"
func defeated_boss_key(boss_id: String, all_cleared := false) -> String:
	if all_cleared:
		return ALL_CLEARED_KEY
	return String(BOSS_DEFEAT_KEYS.get(boss_id.strip_edges().to_lower(), ""))
func legacy_floor_key(depth: int) -> String:
	if depth <= 1:
		return ""
	return String(LEGACY_FLOOR_KEYS.get(clampi(depth, 2, 5), ""))
func line_for(key: String) -> Dictionary:
	return lines.get(key, {}).duplicate()
