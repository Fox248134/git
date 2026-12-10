extends RefCounted

const TAU := PI * 2.0
const ATTACK_WINDUP := 0.32
const ATTACK_LUNGE_DISTANCE := 128.0
const ATTACK_HIT_RADIUS := 42.0

var host: Node2D

var enemies: Array[Dictionary]:
	get:
		return host.get("enemies")
	set(value):
		host.set("enemies", value)

var player: Dictionary:
	get:
		return host.get("player")
	set(value):
		host.set("player", value)

var alarm_nodes: Array[Dictionary]:
	get:
		return host.get("alarm_nodes")
	set(value):
		host.set("alarm_nodes", value)

var noises: Array[Dictionary]:
	get:
		return host.get("noises")
	set(value):
		host.set("noises", value)

var difficulty_scale: float:
	get:
		return host.get("difficulty_scale")
	set(value):
		host.set("difficulty_scale", value)

var alert_level: float:
	get:
		return host.get("alert_level")
	set(value):
		host.set("alert_level", value)

var quantum_active: bool:
	get:
		return host.get("quantum_active")
	set(value):
		host.set("quantum_active", value)

var quantum_anchor: Vector2:
	get:
		return host.get("quantum_anchor")
	set(value):
		host.set("quantum_anchor", value)

var quantum_cooldown: float:
	get:
		return host.get("quantum_cooldown")
	set(value):
		host.set("quantum_cooldown", value)


func setup(game: Node2D) -> void:
	host = game


func make_enemy(enemy_id: int, position: Vector2, patrol: Array) -> Dictionary:
	return {
		"id": enemy_id,
		"pos": position,
		"radius": 13.0,
		"angle": PI,
		"patrol": patrol.duplicate(),
		"patrol_index": 1,
		"state": "patrol",
		"target": position,
		"timer": 0.0,
		"stun": 0.0,
		"suspicion": 0.0,
		"heard_noise_id": -1,
		"search_origin": position,
		"search_index": -1,
		"attack_timer": 0.0,
		"attack_target": position,
		"attack_cooldown": 0.0,
		"hp": 2,
		"reveal": 0.0,
		"flash": 0.0,
	}


func nearest_alarm_node(max_distance: float) -> Dictionary:
	var nearest: Dictionary = {}
	var nearest_distance: float = max_distance
	for node in alarm_nodes:
		if node["disabled"]:
			continue
		var distance: float = player["pos"].distance_to(node["pos"])
		if distance < nearest_distance:
			nearest = node
			nearest_distance = distance
	return nearest


func update_alarm_nodes(delta: float) -> void:
	for node in alarm_nodes:
		node["phase"] += delta
		node["pulse"] = maxf(0.0, node["pulse"] - delta)
		node["cooldown"] = maxf(0.0, node["cooldown"] - delta)
		if node["disabled"] or node["cooldown"] > 0.0:
			continue
		if player["pos"].distance_to(node["pos"]) <= node["radius"] and host.call("_line_of_sight", node["pos"], player["pos"]):
			node["cooldown"] = 8.0
			node["pulse"] = 1.0
			alert_level = minf(1.0, alert_level + 0.32)
			host.call("_add_noise", node["pos"], 760.0 * difficulty_scale, "alarm", 2.8)
			host.call("_set_message", "共振警报已触发：猎手正赶往警报节点搜寻。")


func update(delta: float) -> void:
	for enemy in enemies:
		if enemy["hp"] <= 0:
			continue
		enemy["flash"] = maxf(0.0, enemy["flash"] - delta)
		enemy["reveal"] = maxf(0.0, enemy["reveal"] - delta)
		enemy["stun"] = maxf(0.0, enemy["stun"] - delta)
		enemy["attack_cooldown"] = maxf(0.0, enemy["attack_cooldown"] - delta)
		if enemy["stun"] > 0.0:
			continue
		if enemy["state"] == "windup":
			_update_attack(enemy, delta)
			continue

		var alert_boost: float = 1.0 + alert_level * 0.12
		var vision_range: float = 315.0 * difficulty_scale * alert_boost
		var view_angle: float = minf(1.22, 0.86 * difficulty_scale * alert_boost)
		var player_visible: bool = host.call("_can_see", enemy, player["pos"], vision_range, view_angle)
		var anchor_visible: bool = quantum_active and host.call("_can_see", enemy, quantum_anchor, vision_range, view_angle)
		if quantum_active and (player_visible or anchor_visible):
			quantum_active = false
			quantum_cooldown = 1.6
			enemy["state"] = "investigate"
			enemy["target"] = player["pos"] if player_visible else quantum_anchor
			enemy["timer"] = 2.0
			host.call("_set_message", "被观察到了：量子态坍缩！")

		if player_visible:
			enemy["suspicion"] = minf(1.0, enemy["suspicion"] + delta * 1.8 * difficulty_scale)
			if enemy["suspicion"] >= 0.72:
				enemy["state"] = "hunt"
				enemy["target"] = player["pos"]
				enemy["timer"] = 2.2
				alert_level = minf(1.0, alert_level + delta * 0.65)
			elif enemy["state"] not in ["hunt", "investigate"]:
				enemy["state"] = "investigate"
				enemy["target"] = player["pos"]
				enemy["timer"] = 0.8
		else:
			enemy["suspicion"] = maxf(0.0, enemy["suspicion"] - delta * 0.55)

		if enemy["state"] != "hunt":
			var sound: Dictionary = _nearest_sound(enemy["pos"])
			if not sound.is_empty() and sound["id"] != enemy["heard_noise_id"]and enemy["pos"].distance_to(sound["pos"]) < 400.0:
				enemy["heard_noise_id"] = sound["id"]
				enemy["state"] = "investigate"
				enemy["target"] = sound["pos"]
				enemy["search_origin"] = sound["pos"]
				enemy["search_index"] = -1
				enemy["timer"] = 3.2 if sound["kind"] in ["sonar", "alarm"] else 1.8

		_update_enemy_state(enemy, delta, player_visible and enemy["suspicion"] >= 0.72)

	alert_level = maxf(0.0, alert_level - delta * (0.025 if _any_hunter() else 0.09))


func _update_enemy_state(enemy: Dictionary, delta: float, player_visible: bool) -> void:
	var target: Vector2 = enemy["target"]
	var speed: float = 49.0 * difficulty_scale * (1.0 + alert_level * 0.12)
	match enemy["state"]:
		"hunt":
			enemy["timer"] -= delta
			if not player_visible and enemy["timer"] <= 0.0:
				enemy["state"] = "search"
				enemy["search_origin"] = enemy["target"]
				enemy["search_index"] = -1
				_advance_search_target(enemy)
			target = enemy["target"]
			speed = 220.0 * difficulty_scale * (1.0 + alert_level * 0.16)
		"investigate":
			enemy["timer"] -= delta
			target = enemy["target"]
			speed = 69.0 * difficulty_scale
			if enemy["pos"].distance_to(target) < 20.0:
				enemy["state"] = "search"
				enemy["search_index"] = -1
				_advance_search_target(enemy)
				target = enemy["target"]
			elif enemy["timer"] <= 0.0:
				enemy["state"] = "patrol"
		"search":
			enemy["timer"] -= delta
			target = enemy["target"]
			speed = 53.0 * difficulty_scale
			if enemy["timer"] <= 0.0 or enemy["pos"].distance_to(target) < 15.0:
				_advance_search_target(enemy)
				target = enemy["target"]
		_:
			var patrol: Array = enemy["patrol"]
			target = patrol[enemy["patrol_index"]]
			if enemy["pos"].distance_to(target) < 12.0:
				enemy["patrol_index"] = (enemy["patrol_index"] + 1) % patrol.size()
				target = patrol[enemy["patrol_index"]]
	if enemy["state"] == "patrol":
		var patrol_path: Array = enemy["patrol"]
		target = patrol_path[enemy["patrol_index"]]
	if enemy["pos"].distance_to(target) > 4.0:
		enemy["angle"] = enemy["pos"].angle_to_point(target)
		host.call("_move_actor", enemy, Vector2.RIGHT.rotated(enemy["angle"]) * speed * delta)

	if enemy["state"] == "hunt" and enemy["attack_cooldown"] <= 0.0 and enemy["pos"].distance_to(player["pos"]) < 78.0:
		enemy["state"] = "windup"
		enemy["attack_timer"] = ATTACK_WINDUP
		enemy["attack_target"] = player["pos"]
		enemy["angle"] = enemy["pos"].angle_to_point(player["pos"])


func _advance_search_target(enemy: Dictionary) -> void:
	enemy["search_index"] += 1
	if enemy["search_index"] >= 4:
		enemy["state"] = "patrol"
		return
	var phase: float = float(enemy["id"]) * 1.73 + float(enemy["search_index"]) * TAU / 4.0
	var radius: float = 30.0 + float((enemy["id"] + enemy["search_index"]) % 2) * 22.0
	var candidate: Vector2 = enemy["search_origin"] + Vector2.RIGHT.rotated(phase) * radius
	enemy["target"] = candidate if host.call("_can_occupy", candidate, enemy["radius"]) else enemy["search_origin"]
	enemy["timer"] = 1.05


func _update_attack(enemy: Dictionary, delta: float) -> void:
	enemy["attack_timer"] -= delta
	if enemy["attack_timer"] > 0.0:
		return
	var attack_target: Vector2 = enemy["attack_target"]
	var player_offset: Vector2 = player["pos"] - enemy["pos"]
	if player_offset.length_squared() > 0.0:
		enemy["angle"] = player_offset.angle()
		host.call("_move_actor", enemy, player_offset.normalized() * minf(player_offset.length(), ATTACK_LUNGE_DISTANCE))
	attack_target = player["pos"]
	var hit: bool = player["pos"].distance_to(enemy["pos"]) <= ATTACK_HIT_RADIUS
	enemy["attack_cooldown"] = 1.65
	enemy["search_origin"] = attack_target
	enemy["search_index"] = -1
	enemy["state"] = "search"
	_advance_search_target(enemy)
	if not hit or player["invulnerable"] > 0.0:
		host.call("_set_message", "蓄力攻击落空，趁机拉开距离。")
		return
	player["hp"] -= 1
	player["invulnerable"] = 1.15
	player["stun"] = 0.18
	host.set("shake_time", 0.24)
	host.set("shake_strength", 5.0)
	var knockback: Vector2 = enemy["pos"].direction_to(player["pos"]) * 35.0
	host.call("_move_actor", player, knockback)
	AudioManager.play("hit")
	if player["hp"] <= 0:
		host.call("_finish_run", false)
	else:
		host.call("_set_message", "信号受损！红色预警后及时闪避。")


func _nearest_sound(position: Vector2) -> Dictionary:
	var nearest: Dictionary = {}
	var nearest_distance: float = INF
	for sound in noises:
		var distance: float = position.distance_to(sound["pos"])
		if sound["life"] > 0.0 and distance < sound["radius"] and distance < nearest_distance:
			if host.call("_line_of_sight", position, sound["pos"]) or distance < sound["radius"] * 0.55:
				nearest = sound
				nearest_distance = distance
	return nearest


func _any_hunter() -> bool:
	for enemy in enemies:
		if enemy["state"] == "hunt" and enemy["hp"] > 0:
			return true
	return false
