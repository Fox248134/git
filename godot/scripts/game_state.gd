extends Node

const SAVE_PATH := "user://echoes_save.cfg"
const DEFAULT_SETTINGS := {
	"master_volume": 0.72,
	"screen_shake": true,
	"gamepad_sensitivity": 1.0,
}
const MAX_STAGE := 3
const UPGRADE_LIMITS := {"vitality": 2, "temporal": 2, "sonar": 2}
const UPGRADE_BASE_COSTS := {"vitality": 3, "temporal": 4, "sonar": 3}
const TACTICAL_SKILL_IDS := ["quantum_blast", "rewind_decoy", "void_step"]

var settings: Dictionary = DEFAULT_SETTINGS.duplicate(true)
var total_runs := 0
var completed_runs := 0
var best_time_seconds := 0.0
var current_stage := 1
var unlocked_stage := 1
var launch_selected_stage := false
var loop_count := 0
var total_score := 0
var resonance_tokens := 0
var achievements: Dictionary = {}
var upgrades: Dictionary = {"vitality": 0, "temporal": 0, "sonar": 0}
var unlocked_skills: Array[String] = []
var equipped_skill := ""


func _ready() -> void:
	load_progress()


func load_progress() -> void:
	var config := ConfigFile.new()
	var error := config.load(SAVE_PATH)
	if error == ERR_FILE_NOT_FOUND:
		return
	if error != OK:
		push_warning("Could not load save data (%s); defaults will be used." % error_string(error))
		return

	for key in DEFAULT_SETTINGS:
		settings[key] = config.get_value("settings", key, DEFAULT_SETTINGS[key])
	total_runs = int(config.get_value("progress", "total_runs", 0))
	completed_runs = int(config.get_value("progress", "completed_runs", 0))
	best_time_seconds = float(config.get_value("progress", "best_time_seconds", 0.0))
	current_stage = clampi(int(config.get_value("progress", "current_stage", 1)), 1, MAX_STAGE)
	unlocked_stage = clampi(int(config.get_value("progress", "unlocked_stage", 1)), 1, MAX_STAGE)
	loop_count = maxi(0, int(config.get_value("progress", "loop_count", 0)))
	total_score = maxi(0, int(config.get_value("progress", "total_score", 0)))
	resonance_tokens = maxi(0, int(config.get_value("progress", "resonance_tokens", 0)))
	achievements = config.get_value("achievements", "unlocked", {})
	var stored_upgrades: Dictionary = config.get_value("progress", "upgrades", {})
	for key in upgrades:
		upgrades[key] = clampi(int(stored_upgrades.get(key, 0)), 0, UPGRADE_LIMITS[key])
	unlocked_skills.clear()
	var stored_unlocked_skills: Array = config.get_value("progress", "unlocked_skills", [])
	for skill_id in stored_unlocked_skills:
		if skill_id is String and TACTICAL_SKILL_IDS.has(skill_id) and not unlocked_skills.has(skill_id):
			unlocked_skills.append(skill_id)
	var stored_tactical_skills: Dictionary = config.get_value("progress", "tactical_skills", {})
	for skill_id in TACTICAL_SKILL_IDS:
		if bool(stored_tactical_skills.get(skill_id, false)) and not unlocked_skills.has(skill_id):
			unlocked_skills.append(skill_id)
	equipped_skill = str(config.get_value("progress", "equipped_skill", ""))
	if not unlocked_skills.has(equipped_skill):
		equipped_skill = ""


func save_progress() -> Error:
	var config := ConfigFile.new()
	for key in settings:
		config.set_value("settings", key, settings[key])
	config.set_value("progress", "total_runs", total_runs)
	config.set_value("progress", "completed_runs", completed_runs)
	config.set_value("progress", "best_time_seconds", best_time_seconds)
	config.set_value("progress", "current_stage", current_stage)
	config.set_value("progress", "unlocked_stage", unlocked_stage)
	config.set_value("progress", "loop_count", loop_count)
	config.set_value("progress", "total_score", total_score)
	config.set_value("progress", "resonance_tokens", resonance_tokens)
	config.set_value("progress", "upgrades", upgrades)
	config.set_value("progress", "unlocked_skills", unlocked_skills)
	config.set_value("progress", "equipped_skill", equipped_skill)
	config.set_value("achievements", "unlocked", achievements)
	var error := config.save(SAVE_PATH)
	if error != OK:
		push_error("Could not save game data (%s)." % error_string(error))
	return error


func unlock_tactical_skill(skill_id: String) -> bool:
	if not TACTICAL_SKILL_IDS.has(skill_id):
		push_error("Unknown tactical skill: %s" % skill_id)
		return false
	if unlocked_skills.has(skill_id):
		return true
	unlocked_skills.append(skill_id)
	var save_error: Error = save_progress()
	if save_error != OK:
		unlocked_skills.erase(skill_id)
		return false
	return true


func select_tactical_skill(skill_id: String) -> bool:
	if not TACTICAL_SKILL_IDS.has(skill_id):
		push_error("Unknown tactical skill: %s" % skill_id)
		return false
	var was_unlocked: bool = unlocked_skills.has(skill_id)
	var previous_equipped_skill: String = equipped_skill
	if not was_unlocked:
		unlocked_skills.append(skill_id)
	equipped_skill = skill_id
	var save_error: Error = save_progress()
	if save_error != OK:
		if not was_unlocked:
			unlocked_skills.erase(skill_id)
		equipped_skill = previous_equipped_skill
		return false
	return true


func record_stage(
	stage: int,
	loop: int,
	run_time: float,
	health_left: int,
	max_health: int,
	kills: int,
	shards: int,
	echo_hits: int,
	alert: float,
	split_used := false
) -> Dictionary:
	total_runs += 1
	completed_runs += 1
	if best_time_seconds <= 0.0 or run_time < best_time_seconds:
		best_time_seconds = run_time
	var base_score: int = shards * 350 + kills * 220 + echo_hits * 90
	base_score += maxi(0, 850 - int(run_time * 4.0))
	base_score += int(500.0 * float(health_left) / float(maxi(1, max_health)))
	if health_left == max_health:
		base_score += 250
	if alert < 0.2:
		base_score += 350
	var score: int = int(base_score * (1.0 + loop * 0.3 + (stage - 1) * 0.12))
	var rank: String = "S" if score >= 3300 else "A" if score >= 2400 else "B" if score >= 1600 else "C"
	var reward: int = 2 + int(score / 1500) + (2 if rank == "S" else 1 if rank == "A" else 0) + loop
	total_score += score
	resonance_tokens += reward
	current_stage = stage
	loop_count = loop
	if stage < MAX_STAGE:
		unlocked_stage = maxi(unlocked_stage, stage + 1)
		current_stage = stage + 1
	else:
		current_stage = 1
		loop_count = loop + 1
	unlock_achievement("first_escape")
	if echo_hits > 0:
		unlock_achievement("echo_strike")
	if split_used:
		unlock_achievement("observer_effect")
	if rank == "S":
		unlock_achievement("perfect_signal")
	save_progress()
	return {
		"score": score,
		"rank": rank,
		"reward": reward,
		"next_stage": current_stage,
		"next_loop": loop_count,
	}


func record_run(victory: bool, elapsed: float, run_echo_hits: int) -> Dictionary:
	if not victory:
		return record_failure(0, 0, run_echo_hits)
	var max_health: int = 3 + int(upgrades.get("vitality", 0))
	return record_stage(
		current_stage,
		loop_count,
		elapsed,
		max_health,
		max_health,
		0,
		3,
		run_echo_hits,
		0.0
	)


func record_failure(kills: int, shards: int, echo_hits: int) -> Dictionary:
	total_runs += 1
	var score: int = kills * 120 + echo_hits * 60 + shards * 180
	var reward: int = int(shards / 2)
	total_score += score
	resonance_tokens += reward
	save_progress()
	return {"score": score, "reward": reward}


func upgrade_cost(upgrade_id: String) -> int:
	if not UPGRADE_BASE_COSTS.has(upgrade_id):
		return -1
	var level: int = int(upgrades.get(upgrade_id, 0))
	if level >= UPGRADE_LIMITS[upgrade_id]:
		return -1
	return int(UPGRADE_BASE_COSTS[upgrade_id]) + level * 2


func purchase_upgrade(upgrade_id: String) -> bool:
	var cost := upgrade_cost(upgrade_id)
	if cost < 0 or resonance_tokens < cost:
		return false
	resonance_tokens -= cost
	upgrades[upgrade_id] = int(upgrades.get(upgrade_id, 0)) + 1
	return save_progress() == OK


func difficulty_multiplier(stage: int, loop: int) -> float:
	return 1.0 + 0.2 * (stage - 1) + 0.5 * loop


func unlock_achievement(achievement_id: String) -> void:
	if bool(achievements.get(achievement_id, false)):
		return
	achievements[achievement_id] = true
	save_progress()
	var steam_bridge: Node = get_node_or_null("/root/SteamBridge")
	if steam_bridge != null:
		steam_bridge.unlock_achievement(achievement_id)
