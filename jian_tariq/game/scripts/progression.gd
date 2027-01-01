class_name ProgressionManager
extends RefCounted

const DEFAULT_SAVE_PATH := "user://progression.json"

const LEVELS := [
	{
		"id": 1,
		"title": "Level 1: Introductory Duel",
		"objective_text": "Defeat Tariq in a short duel",
		"type": "duel",
		"target": 1.0,
		"p2_hp": 70.0,
		"p2_ai": 2,
		"reward_combo": "unlock_kf_twin_dragon",
		"reward_stance": StanceData.Stance.KUNG_FU,
		"reward_label": "Twin Dragon Sequence (Kung Fu)",
	},
	{
		"id": 2,
		"title": "Level 2: Shifting Scoring Zone",
		"objective_text": "Hold the glowing zone for 4.0 s",
		"type": "zone",
		"target": 4.0,
		"p2_hp": 100.0,
		"p2_ai": 2,
		"reward_combo": "unlock_karate_flow_kf",
		"reward_stance": StanceData.Stance.KARATE,
		"reward_label": "Shuto -> Kung Fu Flow (Karate)",
	},
	{
		"id": 3,
		"title": "Level 3: Rival Ring-Edge Pressure",
		"objective_text": "Land 3 strikes with Tariq in the rival zone",
		"type": "position",
		"target": 3.0,
		"p2_hp": 100.0,
		"p2_ai": 2,
		"reward_combo": "unlock_mma_reposition_karate",
		"reward_stance": StanceData.Stance.MMA,
		"reward_label": "MMA Pivot -> Karate (MMA)",
	},
]

const STANCE_UNLOCK_COMBO := {
	StanceData.Stance.KUNG_FU: "unlock_kf_twin_dragon",
	StanceData.Stance.KARATE: "unlock_karate_flow_kf",
	StanceData.Stance.MMA: "unlock_mma_reposition_karate",
}

var save_path := DEFAULT_SAVE_PATH
var cleared_levels: Array[int] = []
var unlocked_combos: Array[String] = []
# Competitive fairness rule: 2P Versus grants equal access to all combos by default,
# while solo progression tracks earned unlocks.
var competitive_equal_access := true

func _init(path := DEFAULT_SAVE_PATH) -> void:
	save_path = path

static func get_level(level_id: int) -> Dictionary:
	for lv in LEVELS:
		if int(lv["id"]) == level_id:
			return lv
	return {}

func reset_progress() -> void:
	cleared_levels.clear()
	unlocked_combos.clear()

func load_progress() -> bool:
	reset_progress()
	if not FileAccess.file_exists(save_path):
		return false
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false
	var data: Dictionary = parsed
	for lv in data.get("cleared_levels", []):
		var lid := int(lv)
		if lid not in cleared_levels:
			cleared_levels.append(lid)
	for cid in data.get("unlocked_combos", []):
		var s := String(cid)
		if s != "" and s not in unlocked_combos:
			unlocked_combos.append(s)
	if data.has("competitive_equal_access"):
		competitive_equal_access = bool(data["competitive_equal_access"])
	return true

func save_progress() -> bool:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		return false
	var payload := {
		"cleared_levels": cleared_levels,
		"unlocked_combos": unlocked_combos,
		"competitive_equal_access": competitive_equal_access,
	}
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true

func grant_level_reward(level_id: int) -> Dictionary:
	var lv := get_level(level_id)
	if lv.is_empty():
		return {"newly_unlocked": false, "combo_id": "", "combo_label": "", "stance": StanceData.Stance.KUNG_FU}
	if level_id not in cleared_levels:
		cleared_levels.append(level_id)
	var cid: String = lv["reward_combo"]
	var newly := false
	if cid not in unlocked_combos:
		unlocked_combos.append(cid)
		newly = true
	save_progress()
	return {
		"newly_unlocked": newly,
		"combo_id": cid,
		"combo_label": String(lv["reward_label"]),
		"stance": int(lv["reward_stance"]),
	}

func is_combo_unlocked(combo_id: String, is_competitive_2p := false) -> bool:
	if is_competitive_2p and competitive_equal_access:
		return true
	return combo_id in unlocked_combos

func combo_for_stance(st: int) -> String:
	return String(STANCE_UNLOCK_COMBO.get(st, ""))

func required_level_for_stance(st: int) -> int:
	for lv in LEVELS:
		if int(lv["reward_stance"]) == st:
			return int(lv["id"])
	return 1
