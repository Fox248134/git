extends Node

var _steam: Object
var _initialized := false
var _warned := false


func _ready() -> void:
	_initialize_steam()


func _process(_delta: float) -> void:
	if _initialized and _steam.has_method("run_callbacks"):
		_steam.call("run_callbacks")


func unlock_achievement(achievement_id: String) -> void:
	if not _initialized:
		return
	if not _steam.has_method("setAchievement"):
		push_warning("Steamworks runtime is missing setAchievement().")
		return
	var result = _steam.call("setAchievement", achievement_id)
	if result is bool and not result:
		push_warning("Steam did not accept achievement: %s" % achievement_id)
		return
	if _steam.has_method("storeStats"):
		_steam.call("storeStats")


func _initialize_steam() -> void:
	var app_id: int = int(ProjectSettings.get_setting("echoes/steam_app_id", 0))
	if app_id <= 0:
		_warn_unavailable("Set echoes/steam_app_id and install GodotSteam to enable Steamworks.")
		return
	if not Engine.has_singleton("Steam"):
		_warn_unavailable("GodotSteam is not installed; local saves and achievements remain available.")
		return
	_steam = Engine.get_singleton("Steam")
	if not _steam.has_method("steamInitEx"):
		_warn_unavailable("The installed Steamworks runtime does not expose steamInitEx().")
		return
	var result = _steam.call("steamInitEx", true, app_id)
	if result is Dictionary and int(result.get("status", -1)) == 0:
		_initialized = true
	else:
		push_warning("Steam initialization failed: %s" % str(result))


func _warn_unavailable(message: String) -> void:
	if _warned:
		return
	_warned = true
	print("Steamworks disabled: %s" % message)
