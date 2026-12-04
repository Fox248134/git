extends Node

const SAVE_PATH := "user://echoes_save.cfg"
const DEFAULT_SETTINGS := {
	"master_volume": 0.72,
	"screen_shake": true,
	"gamepad_sensitivity": 1.0,
}

var settings: Dictionary = DEFAULT_SETTINGS.duplicate(true)
var total_runs := 0
var completed_runs := 0
var best_time_seconds := 0.0
var achievements: Dictionary = {}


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
	achievements = config.get_value("achievements", "unlocked", {})


func save_progress() -> Error:
	var config := ConfigFile.new()
	for key in settings:
		config.set_value("settings", key, settings[key])
	config.set_value("progress", "total_runs", total_runs)
	config.set_value("progress", "completed_runs", completed_runs)
	config.set_value("progress", "best_time_seconds", best_time_seconds)
	config.set_value("achievements", "unlocked", achievements)
	var error := config.save(SAVE_PATH)
	if error != OK:
		push_error("Could not save game data (%s)." % error_string(error))
	return error


func record_run(victory: bool, run_time: float, echo_hits: int, split_used: bool) -> void:
	total_runs += 1
	if victory:
		completed_runs += 1
		if best_time_seconds <= 0.0 or run_time < best_time_seconds:
			best_time_seconds = run_time
		unlock_achievement("first_escape")
	if echo_hits > 0:
		unlock_achievement("echo_strike")
	if split_used:
		unlock_achievement("observer_effect")
	save_progress()


func unlock_achievement(achievement_id: String) -> void:
	if bool(achievements.get(achievement_id, false)):
		return
	achievements[achievement_id] = true
	save_progress()
	var steam_bridge := get_node_or_null("/root/SteamBridge")
	if steam_bridge != null:
		steam_bridge.unlock_achievement(achievement_id)
