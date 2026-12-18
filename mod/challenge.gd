extends "res://game/drills/objectives/cpu_play_objective.gd"

signal judged(success: bool, reason: String)

const BALLS := 10
const TARGET := Vector3(0, 0, 1.65)
const SETTER := Vector3(1.3, 0, 1.6)
const RADII := [1.55, 1.25, 0.95]
const REACTION := [0.36, 0.29, 0.22]

var attack := false
var level := 0
var attempts := 0
var feeder: Player
var opponents: Array[Player] = []
var back: Array[Player] = []
var front: Array[Player] = []
var rings: Array[Node3D] = []
var ready_to_hit := false
var jumped := false
var age := 0.0
var flight := 0.0
var previous := Vector3.ZERO
var speed := 0.0

func _resize_court(size: Vector2) -> void:
	var host = runner.get_parent()
	var court: Node3D = host._menu_net_node.get_parent()
	court.scale = Vector3(size.x / 4.5, 1, size.y / 9.0)
	host._menu_net_mat.set_shader_parameter("grid", Vector2(46 * court.scale.x, 7))
	ball.court_half_w = size.x
	ball.court_half_l = size.y
	ball.net_half_width = Ball.PHYS.net_half_width * court.scale.x
	ball.antenna_half_width = Ball.PHYS.antenna_half_width * court.scale.x
	host.camera_rig.court_span = size.y
	host._input_collector.aim_max = size + Vector2(1.5, 2.5)
	host._input_collector.aim_min = -host._input_collector.aim_max

func _cancel() -> void:
	var host = runner.get_parent()
	_resize_court(Vector2(host.COURT_HW, host.COURT_HL))

func _begin() -> void:
	required = BALLS
	_resize_court(GameConfig.court_dims(4 if attack else 1))
	player.global_position = Vector3(-2, 0, 5.4) if attack else Vector3(0, 0, 6)
	player.reset_physics_interpolation()
	_refill()
	if attack:
		feeder = spawn_actor(SETTER, 1, 1)
		for i in 4:
			opponents.append(spawn_actor(Vector3.ZERO, -1, 2 + i))
		for i in 3:
			var ring := runner.add_ring(Vector3.ZERO, 1.0, Color("ff795b"))
			ring.get_node("arrow").hide()
			rings.append(ring)
	else:
		feeder = spawn_actor(Vector3.ZERO, -1, 1)
		runner.add_ring(TARGET, RADII[level], Color("35edbb"))
	_prepare()

func _place(body: Player, spot: Vector3) -> void:
	actor_land(body)
	body.global_position = spot
	body.velocity = Vector3.ZERO
	body.face_net()
	body.reset_physics_interpolation()

func _refill() -> void:
	player.stamina = player.FEEL.stamina_max
	player.stamina_locked = false
	player._burnout_hold = 0.0
	player._stam_idle = 0.0

func _prepare() -> void:
	jumped = false
	ready_to_hit = false
	speed = 0
	flight = 0
	if attack:
		var count := randi_range(1, 3)
		front = opponents.slice(0, count)
		back = opponents.slice(count)
		for body in opponents:
			body.contact_state = Player.ContactState.IDLE
		for i in rings.size():
			rings[i].visible = i < back.size()
		# One player per lane, with random depth and gaps between lanes.
		var width := ball.court_half_w
		var lane := 2.0 * width / back.size()
		for i in back.size():
			var x := -width + lane * (i + randf_range(0.23, 0.77))
			_place(back[i], Vector3(x, 0, -randf_range(3.5, ball.court_half_l - 1)))
			rings[i].global_position = back[i].global_position + Vector3.UP * 0.02
		_show_range()
		var center := randf_range(-3.3, 3.3) if level == 0 else randf_range(-2.8, -0.3)
		for i in front.size():
			var offset := (i - (front.size() - 1) * 0.5) * 1.45
			_place(front[i], Vector3(center + offset, 0, -0.58))
	else:
		hitter_reset()
		var spread := 1.0 + level * 1.25
		_place(feeder, Vector3(randf_range(-spread, spread), 0, -1.35))

func _launch() -> void:
	age = 0
	if attack:
		# cpu_set uses the incoming ball height. The waiting ball is below the floor.
		ball.global_position = actor_hands(feeder)
		cpu_set(feeder, Vector3(-2, 0, 1.85))
		ready_to_hit = true
	else:
		var aim := Vector3(randf_range(-ball.court_half_w, ball.court_half_w),
			Ball.PHYS.radius, randf_range(Ball.PHYS.radius, ball.court_half_l))
		var meet := feeder.global_position + Vector3(0, MEET_H, 0.35)
		feed_ball(Vector3(0, 2, -4), meet, 1.25)
		hitter_arm(feeder, aim, randf_range(0.3, 0.55) + 0.2 * level)

func _spike() -> void:
	# Keep the game's spike animation and contact, vary the ballistic flight time.
	var t := randf_range(0.76, 0.93) - 0.17 * level
	var delta := hitter_target - ball.global_position
	# Short targets need more arc to clear the tape. Solve for height at z = 0.
	var fraction := -ball.global_position.z / delta.z
	var rise := Ball.PHYS.net_height + Ball.PHYS.radius + 0.15 - (ball.global_position.y + fraction * delta.y)
	if rise > 0:
		t = maxf(t, sqrt(2 * rise / (Ball.PHYS.gravity * fraction * (1 - fraction))))
	ball.dive_g = 1.0
	ball.vel = delta / t + Vector3.UP * (0.5 * Ball.PHYS.gravity * t)
	ball.arm_spike_lock(Player.TouchKind.SPIKE)
	speed = ball.vel.length()
	ready_to_hit = true

func tick(delta: float) -> void:
	super.tick(delta)
	if state == WAITING or runner.finished:
		return
	age += delta
	if age > 7:
		_finish(false, "TIME")
		return
	if not attack:
		if not ready_to_hit and hitter_tick(delta):
			_spike()
		if state == VERIFYING and ball.vel.y <= 0 and ball.global_position.y <= 2.3:
			if _in_target(ball.global_position):
				_finish(true, "NICE PASS")
		return
	if not jumped and (player.global_position.y > 0.18 or state == VERIFYING):
		jumped = true
		for body in front:
			body.contact_state = Player.ContactState.BLOCK
			actor_jump(body, 8.5)
	if state == VERIFYING:
		flight += delta
		_show_range()
		if _blocked(ball.global_position):
			_finish(false, "BLOCK")
		previous = ball.global_position

func _blocked(pos: Vector3) -> bool:
	for body in front:
		if actor_airborne(body) and body.block_gap(previous, pos) <= 0:
			return true
	return false

func _reach() -> float:
	# Integrate the game's linearly decaying slide over the active dive window.
	var feel := Player.FEEL
	var t := clampf(flight - REACTION[level], 0, feel.dive_time * Player.DIVE_HIT_SHARE)
	return feel.dive_reach + feel.dive_speed * t * (1.0 - t / (2.0 * feel.dive_time))

func _show_range() -> void:
	for ring in rings:
		ring.scale = Vector3.ONE * _reach()

func on_touch(kind: int) -> void:
	if state == WAITING:
		return
	if state != LIVE or not ready_to_hit:
		_finish(false, "TOUCH")
		return
	if attack:
		if kind != Player.TouchKind.SPIKE:
			_finish(false, "SPIKE ONLY")
			return
		previous = ball.global_position
	elif kind != Player.TouchKind.BUMP and not (kind == Player.TouchKind.SET and player.grounded()):
		_finish(false, "RECEIVE ONLY")
		return
	state = VERIFYING

func _in_target(pos: Vector3) -> bool:
	var dist := Vector2(pos.x, pos.z - TARGET.z).length()
	return pos.z > 0 and dist <= RADII[level]

func on_bounce(pos: Vector3) -> void:
	if state == WAITING:
		return
	if state != VERIFYING:
		_finish(false, "MISS")
	elif not attack:
		var ok := _in_target(pos)
		_finish(ok, "NICE PASS" if ok else "OFF TARGET")
	elif _blocked(pos):
		_finish(false, "BLOCK")
	elif pos.z >= 0 or not landing_in(pos) or ball.cross_outside:
		_finish(false, "OUT")
	else:
		for body in back:
			if Vector2(pos.x - body.global_position.x, pos.z - body.global_position.z).length() <= _reach():
				_finish(false, "DIG")
				return
		_finish(true, "KILL")

func on_cross() -> void:
	if not attack and state == VERIFYING:
		_finish(false, "OVER")

func on_wall() -> void:
	_finish(false, "OUT")

func on_net() -> void:
	if not (attack and state == VERIFYING and ball.last_net_over):
		_finish(false, "NET")

func _finish(ok: bool, reason: String) -> void:
	if state == WAITING or runner.finished:
		return
	attempts += 1
	_refill()
	if ok:
		done += 1
	schedule_feed(1.35)
	runner.finished = attempts >= BALLS
	judged.emit(ok, reason)
	if not runner.finished:
		_prepare()
