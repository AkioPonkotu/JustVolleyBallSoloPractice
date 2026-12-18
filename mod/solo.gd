extends Node

const ID := "solo_practice"
const TITLE := "ソロ練習  /  無制限"
const MODES := ["スパイクレシーブ", "スパイク"]
const LEVELS := ["初級", "中級", "上級"]
const SAVE := "user://solo_practice.cfg"

var menu
var challenge
var script_type: GDScript
var scores := ConfigFile.new()
var save_path := SAVE
var save_error := false
var load_error := false
var starting := false
var panel: PanelContainer
var status: Label
var feedback: Label
var choices: VBoxContainer
var selector: Button
var buttons: Array[Button] = []
var last_reason := ""
var dedicated := bool(ProjectSettings.get_setting("solo_practice/dedicated", false))
var picker: CanvasLayer
var previous_mode: ProcessMode

func _ready() -> void:
	get_tree().node_added.connect(_watch)
	set_process(false)

func _watch(node: Node) -> void:
	if node.scene_file_path == "res://game/ui/menu.tscn":
		_attach.call_deferred(node)

func _attach(host) -> void:
	if not is_instance_valid(host) or not host.has_method("_build_drill_runtime"):
		return
	if not host.is_node_ready():
		await host.ready
	menu = host
	var box = menu._box(menu._practice)
	if box == null or menu._drill_runner == null:
		return
	script_type = load(get_script().resource_path.get_base_dir().path_join("challenge.gd"))
	if not script_type or not script_type.can_instantiate():
		return
	if not save_error:
		var result := scores.load(save_path)
		load_error = result != OK and result != ERR_FILE_NOT_FOUND
	selector = menu._menu_btn(TITLE, "primary", _toggle)
	selector.name = "SoloPracticeButton"
	_style(selector, 22)
	box.add_child(selector)
	box.move_child(selector, box.get_child_count() - 2)
	choices = VBoxContainer.new()
	choices.hide()
	box.add_child(choices)
	box.move_child(choices, selector.get_index() + 1)
	buttons.clear()
	for mode in 2:
		var title := Label.new()
		_style(title, 21)
		title.text = MODES[mode]
		title.add_theme_color_override("font_color", selector.get_theme_color("font_color"))
		choices.add_child(title)
		var row := HBoxContainer.new()
		choices.add_child(row)
		for level in 3:
			var button: Button = menu._menu_btn("", "info", _start.bind(mode, level))
			_style(button, 18)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(button)
			buttons.append(button)
	_refresh()
	_build_hud()
	if dedicated:
		_build_picker()
		_show_picker()
		set_process(true)
	print("[SoloPractice] ready")

func _build_picker() -> void:
	menu._show(menu._practice)
	previous_mode = menu.process_mode
	picker = CanvasLayer.new()
	picker.layer = 100
	add_child(picker)
	menu.tree_exiting.connect(picker.queue_free)
	var background := ColorRect.new()
	background.color = Color("101e32")
	picker.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	background.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 530
	stack.add_theme_constant_override("separation", 22)
	center.add_child(stack)
	var heading := Label.new()
	heading.text = TITLE
	_style(heading, 30)
	stack.add_child(heading)
	choices.reparent(stack, false)
	choices.add_theme_constant_override("separation", 12)
	choices.show()
	selector.hide()
	stack.add_child(menu._menu_btn("ゲームを終了", "primary", func(): get_tree().quit()))

func _show_picker() -> void:
	menu.process_mode = Node.PROCESS_MODE_DISABLED
	picker.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	buttons[0].grab_focus()

func _multiplayer_busy() -> bool:
	var net = get_node("/root/Net")
	return net.party or net.active or menu._member_queuing or (menu._qp != null and menu._qp.state != QuickPlay.State.IDLE)

func _style(control: Control, size: int) -> void:
	control.add_theme_font_override("font", UiStyle.font(UiStyle.FONT_XBOLD))
	control.add_theme_font_size_override("font_size", size)

func _toggle() -> void:
	choices.visible = not choices.visible
	selector.text = "閉じる" if choices.visible else TITLE
	var box := selector.get_parent()
	for i in range(1, selector.get_index()):
		box.get_child(i).visible = not choices.visible
	if choices.visible:
		buttons[0].grab_focus()

func _best(mode: int, level: int) -> int:
	return int(scores.get_value("streak_%d" % mode, str(level), 0))

func _refresh() -> void:
	for i in buttons.size():
		buttons[i].text = "%s  %d連続" % [LEVELS[i % 3], _best(i / 3, i % 3)]

func _build_hud() -> void:
	panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.ui.add_child(panel)
	panel.position = Vector2(26, 26)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("101e32ef")
	bg.set_corner_radius_all(14)
	bg.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", bg)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	status = Label.new()
	feedback = Label.new()
	_style(status, 20)
	_style(feedback, 23)
	status.add_theme_color_override("font_color", Color.WHITE)
	stack.add_child(status)
	stack.add_child(feedback)
	panel.hide()

func _start(mode: int, level: int) -> void:
	if menu._freeplay or menu._drill_active != "" or menu._couch_blocks("solo practice"):
		return
	if _multiplayer_busy():
		menu._flash_notice("パーティー・対戦検索を終了してください")
		return
	if dedicated:
		picker.hide()
		menu.process_mode = previous_mode
	menu._drill_return_stage = menu._freeplay_stage
	menu._drill_return_tod = get_node("/root/GameConfig").menu_tod
	menu._swap_stage("void", false, false, true, false, 0)
	menu._drill_active = ID
	menu._enter_freeplay()
	menu._ball_auto_until = 0
	menu.hud.set_freeplay_controls(false)
	menu.hud.set_serve_prompt("")
	menu._fp_hint.hide()
	_begin(mode, level)

func _begin(mode: int, level: int) -> void:
	starting = true
	var runner = menu._drill_runner
	# Initialize the native countdown and input locks without recording a stock drill.
	runner.cancel()
	runner.active = true
	runner.elapsed = 0.0
	runner.clock_started = false
	runner.countdown = runner.COUNTDOWN
	runner.go_time = 0.0
	runner.epoch += 1
	runner._ball_side = 0.0
	runner._last_strike = runner.ball.strike_seq
	runner._reset_actor()
	runner.drill_id = ID
	challenge = script_type.new()
	challenge.attack = mode == 1
	challenge.level = level
	runner.objective = challenge
	challenge.begin(runner)
	# Let the game's deferred actor setup finish before another F5 can free them.
	set_deferred("starting", false)
	challenge.judged.connect(_judged)
	last_reason = ""
	feedback.add_theme_color_override("font_color", Color("70f5cd"))
	panel.show()
	set_process(true)

func _judged(ok: bool, reason: String) -> void:
	var mode := int(challenge.attack)
	var level: int = challenge.level
	last_reason = ("+1   " if ok else "×   ") + reason
	feedback.add_theme_color_override("font_color", Color("70f5cd" if ok else "ffab91"))
	if challenge.longest_streak > _best(mode, level):
		scores.set_value("streak_%d" % mode, str(level), challenge.longest_streak)
		save_error = true
		_refresh()
	if save_error:
		_flush_scores()
		last_reason += "   記録の保存に失敗" if save_error else "   自己ベスト更新"

func _flush_scores() -> void:
	if save_error and not load_error:
		save_error = scores.save(save_path) != OK

func _exit_tree() -> void:
	_flush_scores()

func _process(_delta: float) -> void:
	if dedicated and is_instance_valid(menu):
		if _multiplayer_busy():
			print("[SoloPractice] Multiplayer detected, closing practice")
			get_tree().quit()
			return
		if picker.visible:
			return
	if not is_instance_valid(menu) or menu._drill_active != ID or menu._drill_runner.objective != challenge:
		_flush_scores()
		if is_instance_valid(panel):
			panel.hide()
		challenge = null
		if dedicated and is_instance_valid(menu):
			_show_picker()
		else:
			set_process(false)
		return
	var mode := int(challenge.attack)
	var level: int = challenge.level
	var runner = challenge.runner
	status.text = "%s / %s   %d点   %d連続   ベスト %d連続   ·   F5 再挑戦   Esc 終了" % [
		MODES[mode], LEVELS[level], challenge.done, challenge.streak, _best(mode, level)]
	if runner.countdown > 0:
		feedback.text = "準備   %d" % ceili(runner.countdown)
	elif challenge.state == challenge.WAITING and last_reason != "":
		feedback.text = last_reason
	else:
		feedback.add_theme_color_override("font_color", Color("70f5cd"))
		var hint := "ブロックとレシーブを抜いてイン"
		if not mode:
			var goal: Vector3 = challenge.receive_goal
			var area := "自陣前方" if goal.z > 0 else ("相手コート左奥" if goal.x < 0 else "相手コート右奥")
			hint = area + "の緑の円へ"
		if challenge.speed > 0:
			hint += "   %.0f km/h" % (challenge.speed * 3.6)
		feedback.text = "%d球目    %s" % [challenge.attempts + 1, hint]

func _input(event: InputEvent) -> void:
	if dedicated and is_instance_valid(picker) and picker.visible:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			get_tree().quit()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F5:
		if challenge != null and is_instance_valid(menu) and menu._drill_active == ID:
			get_viewport().set_input_as_handled()
			if not starting and menu._drill_runner.objective == challenge:
				_begin(int(challenge.attack), challenge.level)
