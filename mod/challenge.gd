extends "res://game/drills/objectives/cpu_play_objective.gd"

signal judged(success: bool, reason: String)

const DIG_TARGET := Vector3(0, 0, -1.65)
const SETTER := Vector3(1.3, 0, 1.6)
const RADII := [0.775, 0.625, 0.475]
const PASS_HEIGHT := 2.3
const CONTACT_HEIGHT := 5.2
const REACTION := [0.24, 0.17, 0.10]
const MIN_SPRINT_TIME := 0.08
const SET_TARGET := Vector3(-2, 0, 1.85)
const LANDING_PAUSE := 0.7
enum Shot { NORMAL, DEEP, FEET }
const SHOTS := [Shot.NORMAL, Shot.NORMAL, Shot.DEEP, Shot.FEET]
const CORNER_INSET := 0.3

var shot := Shot.NORMAL
var attack := false
var level := 0
var attempts := 0
var streak := 0
var longest_streak := 0
var feeder: Player
var receive_goal := Vector3.ZERO
var pass_ring: Node3D
var opponents: Array[Player] = []
var back: Array[Player] = []
var front: Array[Player] = []
var diver: Player
var chaser: Player
var dive_input := PlayerInput.new()
var dig_time := 0.0
var landing_time_left := 0.0
var ready_to_hit := false
var jumped := false
var age := 0.0
var flight := 0.0
var block_touched := false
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
	if player.jumped.is_connected(_block_jump):
		player.jumped.disconnect(_block_jump)
	var host = runner.get_parent()
	_resize_court(Vector2(host.COURT_HW, host.COURT_HL))

func _begin() -> void:
	required = 1
	_resize_court(GameConfig.court_dims(4 if attack else level + 1))
	player.global_position = Vector3(-2, 0, 5.4) if attack else Vector3(0, 0, 6)
	player.reset_physics_interpolation()
	_refill()
	if attack:
		player.jumped.connect(_block_jump)
		feeder = spawn_actor(SETTER, 1, 1)
		for i in 4:
			opponents.append(spawn_actor(Vector3.ZERO, -1, 2 + i))
	else:
		feeder = spawn_actor(Vector3.ZERO, -1, 1)
		pass_ring = runner.add_ring(Vector3.ZERO, RADII[level], Color("35edbb"))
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
		block_touched = false
		diver = null
		chaser = null
		var count := randi_range(1, 3)
		front = opponents.slice(0, count)
		back = opponents.slice(count)
		for body in opponents:
			actor_stop(body)
			body.sprinting = false
			body.clear_action_state()
			body.reset_rally_local_state()
		# One player per lane, with random depth and gaps between lanes.
		var width := ball.court_half_w
		var lane := 2.0 * width / back.size()
		for i in back.size():
			var x := -width + lane * (i + randf_range(0.23, 0.77))
			_place(back[i], Vector3(x, 0, -randf_range(3.5, ball.court_half_l - 1)))
		var center := randf_range(-3.3, 3.3) if level == 0 else randf_range(-2.8, -0.3)
		for i in front.size():
			var offset := (i - (front.size() - 1) * 0.5) * 1.45
			_place(front[i], Vector3(center + offset, 0, -0.58))
	else:
		var options := [-1, 0, 1]
		if receive_goal.z < 0:
			options.erase(int(signf(receive_goal.x)))
		_set_receive_goal(options.pick_random())
		shot = SHOTS.pick_random()
		var spread := 1.0 + level * 1.25
		_place(feeder, Vector3(randf_range(-spread, spread), 0, -0.85))

func _set_receive_goal(corner: int) -> void:
	if corner == 0:
		var span := ball.court_half_w * 0.35
		receive_goal = Vector3(randf_range(-span, span), 0, randf_range(1.1, ball.court_half_l * 0.32))
	else:
		# Keep the entire ring inside the sideline and end line.
		var radius: float = RADII[level]
		receive_goal = Vector3(corner * (ball.court_half_w - radius), 0, radius - ball.court_half_l)
	pass_ring.global_position = receive_goal + Vector3.UP * 0.02

func _launch() -> void:
	age = 0
	if attack:
		actor_face(feeder, SET_TARGET)
		ball.frozen = false
		ball.toss(actor_hands(feeder), 0.0)
		ball.hit(SET_TARGET, Player.TouchKind.SET, 0.0, false)
		feeder.present_authoritative_touch(Player.TouchKind.SET)
		ready_to_hit = true
	else:
		match shot:
			Shot.DEEP:
				var side := -1 if randf() < 0.5 else 1
				hitter_target = Vector3(side * (ball.court_half_w - CORNER_INSET),
					Ball.PHYS.radius, ball.court_half_l - CORNER_INSET)
			Shot.FEET:
				hitter_target = _feet_target()
			Shot.NORMAL:
				hitter_target = Vector3(randf_range(-ball.court_half_w, ball.court_half_w),
					Ball.PHYS.radius, randf_range(0.45, ball.court_half_l))
		var meet := feeder.global_position + Vector3(0, CONTACT_HEIGHT, 0.5)
		feed_ball(Vector3(0, 2, -4), meet, 1.25)
		feeder.aim_point = feeder.global_position + Vector3.BACK

func _feet_target() -> Vector3:
	var pos := player.global_position
	return Vector3(clampf(pos.x, -ball.court_half_w, ball.court_half_w),
		Ball.PHYS.radius, clampf(pos.z, 0.45, ball.court_half_l))

func _spike() -> void:
	actor_strike(feeder, Player.TouchKind.SPIKE, hitter_target, 0.7 + 0.15 * level)
	var delta := hitter_target - ball.global_position
	var g := Ball.PHYS.gravity
	var t := 1.15 - 0.1 * level
	if shot != Shot.DEEP:
		# Solve the low ballistic arc for a sampled launch speed.
		var launch_speed := randf_range(16, 20) + 5 * level
		var b := launch_speed * launch_speed - g * delta.y
		t = sqrt(2 * delta.length_squared() / (b + sqrt(b * b - g * g * delta.length_squared())))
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
	if landing_time_left > 0:
		landing_time_left = move_toward(landing_time_left, 0.0, delta)
		if is_zero_approx(landing_time_left):
			landing_time_left = 0.0
			_reset_for_feed()
		return
	if state == SETTLING:
		_slide_diver(delta)
		dig_time -= delta
		if dig_time <= 0:
			_finish(false, "DIG")
		return
	super.tick(delta)
	if state == WAITING or runner.finished:
		return
	age += delta
	if age > 7:
		_finish(false, "TIME")
		return
	if not attack:
		if not ready_to_hit:
			if shot == Shot.FEET:
				hitter_target = _feet_target()
			var remaining := time_to_height(CONTACT_HEIGHT)
			var impulse := feeder.FEEL.jump_max_velocity
			var ascent := impulse / feeder.FEEL.gravity
			if not jumped and remaining <= ascent:
				jumped = true
				actor_jump(feeder, impulse)
			elif jumped:
				# Face the net at takeoff and ease into the shot before contact.
				var turn := smoothstep(0.0, 1.0, 1.0 - remaining / ascent)
				var direction := hitter_target - feeder.global_position
				var yaw := lerp_angle(0.0, atan2(direction.x, direction.z), turn)
				actor_face(feeder, feeder.global_position + Vector3.BACK.rotated(Vector3.UP, yaw))
			if jumped and remaining <= delta and ball.vel.y < 0:
				_spike()
		if state == VERIFYING:
			if ball.vel.y <= 0 and _touches_goal(previous, ball.global_position):
				_finish(true, "NICE PASS")
			previous = ball.global_position
		return
	_mirror_charge()
	if state == VERIFYING:
		flight += delta
		var blocker := _blocker(ball.global_position)
		if blocker != null:
			block_touched = true
			ball.block_deflect(blocker.block_center(), blocker._block_natural_target(ball))
		elif flight >= REACTION[level] and ball.global_position.z < 0:
			_defend(delta)
		previous = ball.global_position

func _mirror_charge() -> void:
	for body in front:
		if not actor_airborne(body):
			body.contact_state = Player.ContactState.IDLE
			body._jump_charge = player._jump_charge

func _block_jump(_bam: bool) -> void:
	if state != LIVE or runner.finished:
		return
	# The game emits jumped after applying charge and bonuses, before clearing charge.
	for body in front:
		body._jump_charge = 0.0
		body.contact_state = Player.ContactState.BLOCK
		actor_jump(body, player.velocity.y)

func _blocker(pos: Vector3) -> Player:
	if block_touched or ball.cross_outside:
		return null
	for body in front:
		if actor_airborne(body) and body.block_gap(previous, pos) <= 0:
			return body
	return null

func _slide_diver(delta: float) -> void:
	if diver.diving():
		diver._move(dive_input, delta)
		# Drill puppets have no floor collision.
		diver.global_position.y = 0.0
		diver.velocity.y = 0.0
	else:
		diver.velocity = Vector3.ZERO

func _defend(delta: float) -> void:
	if diver == null:
		var height := Player.FEEL.dive_reach_height
		var remaining := time_to_height(height)
		var target := ball.flight_point(height)
		target.y = 0
		target.z = minf(target.z, -Player.DIVE_NET_STOP)
		if chaser == null:
			chaser = back[0]
			for body in back:
				if body.global_position.distance_squared_to(target) < chaser.global_position.distance_squared_to(target):
					chaser = body
		# On slower shots, use the time before the active dive window to close the gap.
		var gap := target - chaser.global_position
		var room := Player.FEEL.dive_body_length
		var run_time := remaining - Player.FEEL.dive_time * Player.DIVE_HIT_SHARE
		if run_time > 0 and gap.length() > room:
			if not chaser.sprinting and run_time < MIN_SPRINT_TIME:
				return
			var approach := target - gap.normalized() * room
			var pace := Player.FEEL.move_speed * Player.FEEL.sprint_speed
			chaser.sprinting = not actor_move(chaser, approach, delta, pace)
			if not chaser.sprinting:
				actor_stop(chaser)
			return
		chaser.sprinting = false
		actor_stop(chaser)
		# Delay a short dive so the defender does not slide past the ball.
		if remaining > delta and gap.length() < remaining * Player.FEEL.dive_speed * 0.75:
			return
		diver = chaser
		actor_face(diver, target)
		diver._start_dive(target)
	_slide_diver(delta)
	if diver.dive_strikes() and diver.ball_path_in_reach(previous, ball.global_position):
		state = SETTLING
		dig_time = 0.65
		diver._dive_touched = true
		actor_strike(diver, Player.TouchKind.BUMP, DIG_TARGET, 0.35)

func on_touch(kind: int) -> void:
	if state == WAITING or state == SETTLING:
		return
	if state != LIVE or not ready_to_hit:
		_finish(false, "TOUCH")
		return
	if attack:
		if kind != Player.TouchKind.SPIKE:
			_finish(false, "SPIKE ONLY")
			return
	elif shot == Shot.FEET and player.diving():
		_finish(false, "NO DIVE")
		return
	elif kind != Player.TouchKind.BUMP and not (kind == Player.TouchKind.SET and player.grounded()):
		_finish(false, "RECEIVE ONLY")
		return
	previous = ball.global_position
	state = VERIFYING

func _touches_goal(start: Vector3, end: Vector3) -> bool:
	if end.y > PASS_HEIGHT:
		return false
	if start.y > PASS_HEIGHT:
		start = start.lerp(end, (start.y - PASS_HEIGHT) / (start.y - end.y))
	# Sweep the ball footprint so even a grazing contact between frames counts.
	var a := Vector2(start.x, start.z)
	var b := Vector2(end.x, end.z)
	var center := Vector2(receive_goal.x, receive_goal.z)
	var closest := Geometry2D.get_closest_point_to_segment(center, a, b)
	var limit: float = RADII[level] + Ball.PHYS.radius
	return closest.distance_to(center) <= limit + 0.000001

func on_bounce(pos: Vector3) -> void:
	if state == WAITING or state == SETTLING:
		return
	if state != VERIFYING:
		_finish(false, "MISS")
	elif not attack:
		var ok := _touches_goal(previous, pos)
		_finish(ok, "NICE PASS" if ok else "OFF TARGET")
	else:
		landing_time_left = LANDING_PAUSE
		if block_touched or _blocker(pos) != null:
			if not landing_in(pos):
				_finish(true, "BLOCK OUT")
			elif pos.z >= 0:
				_finish(false, "BLOCK")
			else:
				_finish(true, "KILL")
		elif pos.z >= 0 or not landing_in(pos) or ball.cross_outside:
			_finish(false, "OUT")
		else:
			_finish(true, "KILL")

func on_cross() -> void:
	if not attack and state == VERIFYING:
		if receive_goal.z > 0:
			_finish(false, "OVER")
		elif ball.cross_outside:
			_finish(false, "OUT")

func on_wall() -> void:
	if attack and state == VERIFYING and block_touched:
		_finish(true, "BLOCK OUT")
	elif state != SETTLING:
		_finish(false, "OUT")

func on_net() -> void:
	if state != SETTLING and not ((attack or receive_goal.z < 0) and state == VERIFYING and ball.last_net_over):
		_finish(false, "NET")

func _finish(ok: bool, reason: String) -> void:
	if state == WAITING or runner.finished:
		return
	if chaser != null:
		chaser.sprinting = false
		actor_stop(chaser)
	attempts += 1
	_refill()
	if ok:
		done += 1
		# Keep the native drill goal ahead of the score for continuous practice.
		required = done + 1
		streak += 1
		longest_streak = maxi(longest_streak, streak)
	else:
		streak = 0
	state = WAITING
	judged.emit(ok, reason)
	if landing_time_left == 0:
		_reset_for_feed()

func _reset_for_feed() -> void:
	if not runner.finished:
		schedule_feed(1.35)
		_prepare()
