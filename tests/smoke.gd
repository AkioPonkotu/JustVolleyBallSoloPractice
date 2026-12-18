extends Node

var failed := false
var contact_height := 0.0

func check(ok: bool, msg: String) -> void:
	if not ok:
		print("FAIL ", msg)
		failed = true

func _ready() -> void:
	SoloPractice.save_path = "user://solo_test_%d.cfg" % OS.get_process_id()
	await get_tree().create_timer(1).timeout
	get_tree().change_scene_to_file("res://game/ui/menu.tscn")
	for i in 60:
		await get_tree().create_timer(0.25).timeout
		if SoloPractice.panel != null:
			break
	var host = SoloPractice.menu
	var record_path := SoloPractice.save_path
	var retry := InputEventKey.new()
	retry.keycode = KEY_F5
	retry.pressed = true
	host.ball.struck.connect(func(pos: Vector3, _power: float, kind: int):
		if kind == Player.TouchKind.SPIKE:
			contact_height = pos.y)
	# Simulate state changes synchronously, without running the network queue.
	var qp = host._qp
	var prior_state = qp.state
	qp.state = QuickPlay.State.SEARCHING
	var shortcut := InputEventKey.new()
	shortcut.keycode = KEY_F6
	shortcut.pressed = true
	SoloPractice._input(shortcut)
	check(SoloPractice.choices.visible and qp.locked.is_connected(SoloPractice._finish_for_match), "queue shortcut and lock signal")
	SoloPractice.buttons[0].pressed.emit()
	check(host._drill_active == SoloPractice.ID and qp.state == QuickPlay.State.SEARCHING, "practice while searching")
	qp.state = prior_state
	await get_tree().process_frame
	await get_tree().process_frame
	qp.state = QuickPlay.State.LOCKED
	SoloPractice._process(0)
	check(host._drill_active == "" and not host._freeplay and SoloPractice.challenge == null, "match cleanup")
	check(qp.state == QuickPlay.State.LOCKED, "preserve lock")
	qp.state = prior_state
	await get_tree().process_frame
	for index in 6:
		await get_tree().process_frame
		SoloPractice.scores.set_value(str(index / 3), str(index % 3), 9)
		check(SoloPractice._best(index / 3, index % 3) == 0, "ignore legacy total")
		SoloPractice.buttons[index].pressed.emit()
		var c = SoloPractice.challenge
		SoloPractice._input(retry)
		check(SoloPractice.challenge == c, "ignore retry during deferred setup")
		var dims: Vector2 = Vector2(7, 12.8) if index >= 3 else [Vector2(4, 8.4), Vector2(5.1, 10.2), Vector2(5.6, 11)][index]
		check(Vector2(c.ball.court_half_w, c.ball.court_half_l).is_equal_approx(dims), "court")
		check(host._menu_net_node.get_parent().scale.is_equal_approx(Vector3(dims.x/4.5, 1, dims.y/9)), "court mesh")
		check(c.level == index % 3 and c.attack == (index >= 3), "selection")
		print("case ", index, " dimensions ", c.ball.court_half_w, " ", c.ball.court_half_l)
		c.runner.countdown = 0.02
		c.shot = c.Shot.NORMAL
		# Let the real physics loop serve the first ball and count a miss.
		contact_height = 0
		var saw_launch := false
		var turn_steps := 0
		var last_turn := 0.0
		for frame in 350:
			await get_tree().physics_frame
			if not c.attack and not saw_launch:
				var yaw: float = c.feeder.visual.rotation.y
				if not c.jumped:
					check(is_zero_approx(yaw), "face net until takeoff")
				else:
					var aim: Vector3 = c.hitter_target - c.feeder.global_position
					var target_yaw := atan2(aim.x, aim.z)
					if absf(target_yaw) > 0.001:
						var turn := yaw / target_yaw
						check(turn >= last_turn - 0.001 and turn - last_turn < 0.12, "smooth rotation")
						if turn > 0.05 and turn < 0.95:
							turn_steps += 1
						last_turn = turn
						if c.ready_to_hit:
							check(turn_steps > 5 and is_equal_approx(turn, 1.0), "face shot at contact")
			if c.ready_to_hit:
				if not saw_launch and c.attack:
					check(c.ball.global_position.y >= 1.8, "set starts at hands")
					check(c.ball.vel.y > 8 and c.ball.vel.y < 10, "zero charge set")
				if not saw_launch and not c.attack:
					check(contact_height > 5 and c.speed >= 15.99 + index * 5, "strong spike")
					print("flight incoming ", index, " height ", contact_height, " speed ", c.speed, " aim ", c.hitter_target)
				saw_launch = true
			if c.attempts > 0:
				break
		check(saw_launch and c.attempts == 1 and c.done == 0, "initial miss")
		# Drive the remaining callbacks at known coordinates.
		var prior := Vector3.ZERO
		for i in range(1, 10):
			if index == 0 and i == 6:
				SoloPractice.save_path = record_path + "/missing.cfg"
			c.state = c.LIVE
			c._launch()
			c.player.global_position = Vector3(1, 0, 4)
			c.player.velocity = Vector3.RIGHT
			c.player.dive_cooldown = 2
			c.player.stamina = 1
			if c.attack:
				check(c.front.size() + c.back.size() == 4 and not c.front.is_empty() and not c.back.is_empty(), "formation")
				var fraction := float(i - 1) / 8.0
				c.player._jump_charge = fraction * Player.FEEL.jump_charge_time
				c._mirror_charge()
				for body in c.front:
					check(body._jump_charge == c.player._jump_charge, "matching charge")
				var launch := lerpf(Player.FEEL.jump_min_velocity, Player.FEEL.jump_max_velocity, fraction)
				c.player.velocity.y = launch
				c.player.jumped.emit(false)
				for body in c.front:
					check(c.actor_airborne(body) and is_equal_approx(body.velocity.y, launch), "matching jump")
					check(body._jump_charge == 0, "release charge")
					c.actor_land(body)
				c.player._jump_charge = 0
				c.player.velocity.y = 0
			else:
				check(c.receive_goal != prior, "moving target")
				if c.receive_goal.z > 0:
					check(absf(c.receive_goal.x) <= dims.x * 0.35 and c.receive_goal.z <= dims.y * 0.32, "front target")
				else:
					check(is_equal_approx(absf(c.receive_goal.x) + c.RADII[index], dims.x), "corner sideline")
					check(is_equal_approx(-c.receive_goal.z + c.RADII[index], dims.y), "corner end line")
				prior = c.receive_goal
				check(c.pass_ring.global_position.is_equal_approx(prior + Vector3.UP * 0.02), "marker")
				var radius: float = [0.775, 0.625, 0.475][index]
				var edge := prior + Vector3.RIGHT * (radius + Ball.PHYS.radius)
				var outside := edge + Vector3.RIGHT * 0.001
				check(c._touches_goal(edge, edge), "tangent contact")
				check(not c._touches_goal(outside, outside), "outside ball radius")
				check(c._touches_goal(edge + Vector3.FORWARD, edge + Vector3.BACK), "swept contact")
				check(not c._touches_goal(prior + Vector3.UP * 4, prior + Vector3.UP * 3), "above target")
				check(absf(c.hitter_target.x) <= dims.x and c.hitter_target.z > 0 and c.hitter_target.z <= dims.y, "target")
			c.ready_to_hit = true
			c.ball.cross_outside = false
			if c.attack:
				c.on_touch(Player.TouchKind.SPIKE)
				match i:
					1: c.on_bounce(Vector3(10, 0, -5))
					2: c.on_wall()
					3, 4, 7, 8:
						var blocker = c.front[0]
						c.actor_jump(blocker)
						blocker.global_position.y = 1
						c.ball.global_position = blocker.block_center()
						c.ball.vel = Vector3(0, -5, -20)
						if i == 3:
							# Clip the outside hand and follow the game's projected flight.
							blocker.global_position.x = 3.5
							c.ball.global_position = blocker.block_center() + Vector3.RIGHT * 0.8
							c.ball.vel = Vector3(6, -5, -24)
						c.previous = c.ball.global_position + Vector3.BACK
						c.tick(0.001)
						check(c.block_touched and c.state == c.VERIFYING, "wait for block result")
						if i != 3:
							check(c.ball.vel.z > 0, "block reflects spike")
						match i:
							3:
								var projected: Vector3 = c.ball.flight_point(Ball.PHYS.radius)
								check(projected.x > dims.x, "edge deflection clears sideline")
								c.on_bounce(projected)
							4: c.on_wall()
							7: c.on_bounce(Vector3(0, 0, 3))
							8: c.on_bounce(Vector3(10, 0, 3))
						check(SoloPractice.last_reason.contains("BLOCK OUT" if i != 7 else "×   BLOCK"), "block result")
					_: c.on_bounce(Vector3(0, 0, -1))
			else:
				c._set_receive_goal((i % 3) - 1)
				prior = c.receive_goal
				c.on_touch(Player.TouchKind.BUMP)
				if c.receive_goal.z < 0 or i == 1:
					c.ball.cross_outside = i == 2
					c.on_cross()
					check((c.state == c.WAITING) == (i in [1, 2]), "crossing decision")
				var landing = c.receive_goal + Vector3.RIGHT * (c.RADII[c.level] + Ball.PHYS.radius - 0.001)
				if i in [1, 2, 7]:
					landing.x += 0.002
				c.previous = landing + Vector3.UP
				c.on_bounce(landing)
			c.on_bounce(Vector3.ZERO)
			check(c.attempts == i + 1, "single count")
			if index == 0 and i == 6:
				check(SoloPractice.save_error, "failed record remains pending")
				SoloPractice.save_path = record_path
			if index == 0 and i == 7:
				check(not SoloPractice.save_error, "retry record on miss")
			check(c.player.global_position == Vector3(1, 0, 4) and c.player.velocity == Vector3.RIGHT, "movement")
			check(c.player.dive_cooldown == 2 and c.player.stamina_frac() == 1, "stamina only")
			if c.attack and i not in [2, 4]:
				var spot: Vector3 = c.opponents[0].global_position
				c.tick(0.69)
				check(c.ready_to_hit and c.opponents[0].global_position == spot, "hold spike landing")
				c.on_bounce(Vector3.ZERO)
				check(c.attempts == i + 1, "ignore repeat bounce during hold")
				c.tick(0.01)
			check(not c.ready_to_hit and c.state == c.WAITING, "reset before next feed")
		check(not c.runner.finished and c.done == 6, "score %d" % c.done)
		check(c.streak == 2 and c.longest_streak == 4, "streak after miss")
		check(SoloPractice.buttons[index].text.ends_with("4連続"), "menu record")
		var saved := ConfigFile.new()
		check(saved.load(SoloPractice.save_path) == OK, "file")
		check(saved.get_value("streak_%d" % int(c.attack), str(c.level), -1) == 4, "record")
		if not c.attack:
			c.shot = c.Shot.DEEP
		var checked_deep := false
		for frame in 350:
			await get_tree().physics_frame
			if not c.attack and c.ready_to_hit and not checked_deep:
				checked_deep = true
				check(is_equal_approx(absf(c.hitter_target.x), dims.x - c.CORNER_INSET), "deep sideline")
				check(is_equal_approx(c.hitter_target.z, dims.y - c.CORNER_INSET), "deep end line")
				check(c.speed < 16 + index * 5, "slow corner")
			if c.attempts == 11:
				break
		check(c.attack or checked_deep, "deep launch")
		check(c.attempts == 11 and not c.runner.finished, "automatic eleventh ball")
		await get_tree().process_frame
		SoloPractice._input(retry)
		check(SoloPractice.challenge.attempts == 0, "retry")
		check(SoloPractice.challenge.longest_streak == 0 and SoloPractice.challenge.streak == 0, "reset streak")
		c = SoloPractice.challenge
		if not c.attack:
			c._set_receive_goal(index - 1)
			c.shot = c.Shot.FEET
		c.runner.countdown = 0.02
		var dug := false
		var sprint_frames := 0
		var moved := false
		for frame in 320:
			await get_tree().physics_frame
			if not c.attack and c.jumped and not moved:
				c.player.global_position.x = 1
				moved = true
			if c.chaser != null and c.chaser.sprinting:
				check(c.diver == null and c.chaser.velocity.length() > Player.FEEL.move_speed, "sprint before dive")
				sprint_frames += 1
			if c.state == c.SETTLING and not dug:
				dug = true
				check(c.diver.diving() and c.diver.global_position.x < 0 and c.ball.vel.y > 0, "dive and return")
			if c.ready_to_hit and c.state == c.LIVE:
				if c.attack and c.ball.vel.y < 0 and c.ball.global_position.y < 3.8:
					for blocker in c.front:
						blocker.global_position.x = 5
					for defender in c.back:
						defender.global_position = Vector3(5, 0, -11)
					if index == 3:
						c.back[0].global_position = Vector3(4, 0, -7)
					elif index == 4:
						c.back[0].global_position = Vector3(0, 0, -7)
					c.ball.hit(Vector3(-2, 0, -8), Player.TouchKind.SPIKE, 0.05 if index == 3 else 0.8, false)
					print("flight start ", c.ball.global_position, " velocity ", c.ball.vel, " net ", Ball.PHYS.net_height)
					c.player.touched.emit(Player.TouchKind.SPIKE)
				elif not c.attack and c.ball.global_position.z > 0 and c.ball.global_position.y < 1.5:
					check(c.hitter_target.is_equal_approx(Vector3(1, Ball.PHYS.radius, 6)), "track feet until strike")
					# Keep the test bump clear of the net regardless of the random feed.
					c.ball.global_position = Vector3(0, 1.4, 5)
					c.ball.hit(c.receive_goal, Player.TouchKind.BUMP, 0.45, false, Vector2.ZERO, true)
					c.player.touched.emit(Player.TouchKind.BUMP)
			if c.attempts > 0:
				break
		print("flight ", index, " ", SoloPractice.last_reason, " sprint frames ", sprint_frames)
		if index == 3:
			check(sprint_frames > 10, "run down slow spike")
		elif index >= 4:
			check(sprint_frames == 0, "dive directly on fast spike")
		if index == 3 or index == 4:
			check(dug and c.done == 0 and SoloPractice.last_reason.contains("DIG"), "physical dig")
		else:
			check(c.done == 1, "physical hit")
		if not c.attack:
			c.state = c.LIVE
			c.ready_to_hit = true
			c.shot = c.Shot.FEET
			c.player._start_dive(Vector3.ZERO)
			c.on_touch(Player.TouchKind.BUMP)
			check(c.attempts == 2 and SoloPractice.last_reason.contains("NO DIVE"), "reject diving pass")
		await get_tree().process_frame
		host._leave_drill()
		check(not c.player.jumped.is_connected(c._block_jump), "jump signal cleanup")
		check(is_equal_approx(host.ball.court_half_w, host.COURT_HW), "restore court")
		await get_tree().process_frame
		await get_tree().process_frame
		check(not SoloPractice.panel.visible and not host._freeplay, "cleanup")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SoloPractice.save_path))
	print("SOLO FAILED" if failed else "SOLO PASS")
	get_tree().quit(int(failed))
