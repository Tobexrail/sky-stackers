class_name Menus
extends CanvasLayer

## Stage 5 menus: main menu, pause, results, leaderboard, settings,
## abandon-confirm dialog and the first-time tutorial overlay. Built
## entirely in code, same style as Hud (dark translucent panels, gold
## title, _s layout scale so fonts read on portrait phones).
##
## This layer runs with process_mode ALWAYS so the pause menu, the
## confirm dialog and Esc-resume all stay interactive while the tree
## is paused (get_tree().paused freezes Main / StackController /
## SkyWorld / camera, but never this layer). The menu screens are
## full-rect STOP controls, so a click on them can never reach Main's
## drop handler; the tutorial overlay is IGNORE except for its Skip /
## Got-it button, so gameplay clicks pass through to drop.
##
## Audio note: settings store music/SFX volumes + mutes and Stage 6
## wires them to the real audio buses (AudioManager.apply_settings),
## so a slider or mute change takes effect immediately.

signal play_requested
signal how_to_requested
signal leaderboard_requested
signal settings_requested
signal resume_requested
signal restart_requested
signal main_menu_requested
signal play_again_requested
signal results_leaderboard_requested
signal tutorial_skip_requested
signal tutorial_done_requested
signal confirm_accepted
signal confirm_cancelled
## Stage 6: a music/SFX volume or mute changed on the settings
## screen — Main applies the new values to the audio buses at once.
signal settings_changed

var settings: SettingsManager = null

var _s: float = 1.0
var _time: float = 0.0
var _current: String = "menu"
var _results_data: Dictionary = {}
var _lb_entries: Array[Dictionary] = []
var _lb_highlight: int = -1
var _lb_return_to: String = "menu"
var _tutorial_step: int = 0
var _tutorial_text: String = ""
var _tutorial_final: bool = false
var _tutorial_visible: bool = false
var _confirm_action: String = ""
var _confirm_origin: String = ""

var _root: Control = null
var _menu_screen: Control = null
var _pause_screen: Control = null
var _results_screen: Control = null
var _leaderboard_screen: Control = null
var _settings_screen: Control = null
var _confirm_screen: Control = null
var _tutorial_overlay: Control = null
var _tutorial_label: Label = null
var _tutorial_button: Button = null
var _results_new_best: Label = null
var _results_score: Label = null
var _results_height: Label = null
var _results_combo: Label = null
var _results_perfects: Label = null
var _results_rank: Label = null
var _lb_rows: VBoxContainer = null
var _lb_empty: Label = null
var _music_slider: HSlider = null
var _sfx_slider: HSlider = null
var _music_value: Label = null
var _sfx_value: Label = null
var _music_mute: CheckButton = null
var _sfx_mute: CheckButton = null


## Decorative mini tower on the main menu: five stacked cartoon
## platforms, gently bobbing. Drawn in code, no gameplay behind it.
class MiniTower extends Control:
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var bob: float = sin(_t * 1.2) * 4.0
		var cols: Array[Color] = [
			Color("#FF6B6B"), Color("#FFB020"), Color("#4ECB71"),
			Color("#4D96FF"), Color("#A855F7"),
		]
		var widths: Array[float] = [1.0, 0.82, 0.64, 0.48, 0.34]
		var h: float = size.y / 5.0
		for i in range(5):
			var w: float = size.x * widths[i]
			var y: float = size.y - float(i + 1) * h + bob * (1.0 - float(i) * 0.15)
			var style := StyleBoxFlat.new()
			style.bg_color = cols[i]
			style.set_corner_radius_all(5)
			style.border_color = cols[i].darkened(0.30)
			style.set_border_width_all(2)
			draw_style_box(style, Rect2((size.x - w) * 0.5, y, w, h - 3.0))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_s = _compute_layout_scale()
	_build()
	get_viewport().size_changed.connect(_on_size_changed)


func _process(delta: float) -> void:
	_time += delta


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		# Esc while paused (or while the abandon dialog is up): Main is
		# frozen by the pause, so this layer owns the key. Esc resumes
		# from the pause menu, or cancels the confirm dialog back to
		# wherever it came from. Esc does nothing on the other screens.
		# The event is marked handled after acting: without this, the
		# viewport keeps propagating the SAME keypress to Main, whose
		# own Escape handler would instantly undo it (resume -> Main
		# re-pauses; dialog-cancel -> Main pauses a live run). Found
		# 10 Dec 2026 in the browser: Esc to resume left the game
		# paused, and Esc cancelling a dialog opened the pause menu.
		if k.keycode == KEY_ESCAPE:
			if _confirm_screen != null and _confirm_screen.visible:
				confirm_cancelled.emit()
				get_viewport().set_input_as_handled()
			elif _pause_screen != null and _pause_screen.visible:
				resume_requested.emit()
				get_viewport().set_input_as_handled()


func _on_size_changed() -> void:
	var new_s: float = _compute_layout_scale()
	if absf(new_s - _s) > 0.05:
		_s = new_s
		_build()
		_apply_state()


func _compute_layout_scale() -> float:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if vp_size.x <= 0.0:
		return 1.0
	var window_px: float = float(get_tree().root.size.x)
	if window_px <= 0.0:
		return 1.0
	var stretch_scale: float = window_px / vp_size.x
	if stretch_scale <= 0.0:
		return 1.0
	return clampf(1.0 / stretch_scale, 1.0, 3.0)


# ---------------------------------------------------------------- build

func _build() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
		_menu_screen = null
		_pause_screen = null
		_results_screen = null
		_leaderboard_screen = null
		_settings_screen = null
		_confirm_screen = null
		_tutorial_overlay = null
		_tutorial_label = null
		_tutorial_button = null
		_results_new_best = null
		_results_score = null
		_results_height = null
		_results_combo = null
		_results_perfects = null
		_results_rank = null
		_lb_rows = null
		_lb_empty = null
		_music_slider = null
		_sfx_slider = null
		_music_value = null
		_sfx_value = null
		_music_mute = null
		_sfx_mute = null

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_root = root
	_build_menu(root)
	_build_pause(root)
	_build_results(root)
	_build_leaderboard(root)
	_build_settings(root)
	_build_confirm(root)
	_build_tutorial(root)


func _screen_root(parent: Control, dim: float) -> Control:
	var screen := Control.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_STOP
	screen.visible = false
	parent.add_child(screen)
	if dim > 0.0:
		var shade := ColorRect.new()
		shade.color = Color(0.05, 0.08, 0.15, dim)
		shade.set_anchors_preset(Control.PRESET_FULL_RECT)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		screen.add_child(shade)
	return screen


func _panel_style(alpha: float = 0.82) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.18, alpha)
	style.set_corner_radius_all(int(round(12.0 * _s)))
	style.content_margin_left = 24.0 * _s
	style.content_margin_right = 24.0 * _s
	style.content_margin_top = 18.0 * _s
	style.content_margin_bottom = 18.0 * _s
	return style


func _make_label(text: String, font_size: int, parent: Control, color: Color = GameConfig.TEXT_COLOR) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", int(round(float(font_size) * _s)))
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", GameConfig.TEXT_SHADOW)
	label.add_theme_constant_override("outline_size", int(round(6.0 * _s)))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _make_button(text: String, font_size: int, min_size: Vector2, on_pressed: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", int(round(float(font_size) * _s)))
	btn.custom_minimum_size = Vector2(min_size.x * _s, min_size.y * _s)
	btn.pressed.connect(on_pressed)
	return btn


func _center_panel(screen: Control, min_width: float) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	# Cap the panel at 92% of the canvas width: on a portrait phone
	# _s=3 would otherwise make a 520-wide panel 1560 canvas units —
	# wider than the 1280 canvas — and it would clip off-screen.
	var vp_w: float = get_viewport().get_visible_rect().size.x
	panel.custom_minimum_size = Vector2(minf(min_width * _s, vp_w * 0.92), 0.0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(round(12.0 * _s)))
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)
	return box


# ---------------------------------------------------------------- menu

func _build_menu(parent: Control) -> void:
	var screen := _screen_root(parent, 0.25)
	_menu_screen = screen
	# Title font: 64 base, but capped so the 12-char title never exceeds
	# the canvas width — at _s=3 (portrait phone) the uncapped 192
	# canvas-unit font rendered ~1380 units wide on a 1280 canvas and
	# clipped off both edges.
	var vp_w: float = get_viewport().get_visible_rect().size.x
	var title_font: int = int(round(minf(64.0, vp_w * 0.13 / _s)))
	var title := _make_label("SKY STACKERS", title_font, screen, GameConfig.PERFECT_TEXT_COLOR)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.anchor_left = 0.5
	title.anchor_right = 0.5
	title.offset_left = -420.0 * _s
	title.offset_right = 420.0 * _s
	title.offset_top = 52.0 * _s
	title.offset_bottom = 140.0 * _s
	var sub := _make_label("BUILD HIGH. RISK EVERYTHING.", 22, screen)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.anchor_left = 0.5
	sub.anchor_right = 0.5
	sub.offset_left = -420.0 * _s
	sub.offset_right = 420.0 * _s
	sub.offset_top = 140.0 * _s
	sub.offset_bottom = 172.0 * _s
	var tower := MiniTower.new()
	tower.anchor_left = 0.5
	tower.anchor_right = 0.5
	tower.offset_left = -120.0 * _s
	tower.offset_right = 120.0 * _s
	tower.offset_top = 192.0 * _s
	tower.offset_bottom = 322.0 * _s
	tower.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(tower)
	var box := VBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.offset_left = -170.0 * _s
	box.offset_right = 170.0 * _s
	box.offset_top = 356.0 * _s
	box.offset_bottom = 648.0 * _s
	box.add_theme_constant_override("separation", int(round(12.0 * _s)))
	screen.add_child(box)
	box.add_child(_make_button("PLAY", 28, Vector2(340, 64), func() -> void: play_requested.emit()))
	box.add_child(_make_button("LEADERBOARD", 22, Vector2(340, 52), func() -> void: leaderboard_requested.emit()))
	box.add_child(_make_button("SETTINGS", 22, Vector2(340, 52), func() -> void: settings_requested.emit()))
	box.add_child(_make_button("HOW TO PLAY", 22, Vector2(340, 52), func() -> void: how_to_requested.emit()))


# ---------------------------------------------------------------- pause

func _build_pause(parent: Control) -> void:
	var screen := _screen_root(parent, 0.45)
	_pause_screen = screen
	var box := _center_panel(screen, 420.0)
	var title := _make_label("PAUSED", 44, box)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_make_button("RESUME", 24, Vector2(280, 56), func() -> void: resume_requested.emit()))
	box.add_child(_make_button("RESTART", 24, Vector2(280, 56), func() -> void: restart_requested.emit()))
	box.add_child(_make_button("MAIN MENU", 24, Vector2(280, 56), func() -> void: main_menu_requested.emit()))
	var hint := _make_label("Esc to resume", 18, box)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


# ---------------------------------------------------------------- results

func _build_results(parent: Control) -> void:
	var screen := _screen_root(parent, 0.45)
	_results_screen = screen
	var box := _center_panel(screen, 460.0)
	var title := _make_label("RESULTS", 40, box)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_results_new_best = _make_label("NEW PERSONAL BEST!", 30, box, GameConfig.PERFECT_TEXT_COLOR)
	_results_new_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_results_score = _make_label("Score: 0", 30, box)
	_results_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_results_height = _make_label("Height: 0", 26, box)
	_results_height.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_results_combo = _make_label("Best Combo: 0", 26, box)
	_results_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_results_perfects = _make_label("Perfect Placements: 0", 26, box)
	_results_perfects.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_results_rank = _make_label("", 22, box, GameConfig.PERFECT_TEXT_COLOR)
	_results_rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_make_button("PLAY AGAIN", 24, Vector2(280, 56), func() -> void: play_again_requested.emit()))
	box.add_child(_make_button("LEADERBOARD", 22, Vector2(280, 52), func() -> void: results_leaderboard_requested.emit()))
	box.add_child(_make_button("MAIN MENU", 22, Vector2(280, 52), func() -> void: main_menu_requested.emit()))
	var hint := _make_label("or press R / Enter", 18, box)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


# ---------------------------------------------------------------- leaderboard

func _build_leaderboard(parent: Control) -> void:
	var screen := _screen_root(parent, 0.45)
	_leaderboard_screen = screen
	var box := _center_panel(screen, 480.0)
	var title := _make_label("LEADERBOARD", 40, box)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var note := _make_label("Top 10 runs on this device", 18, box)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lb_empty = _make_label("No runs yet — play a round!", 22, box)
	_lb_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lb_rows = VBoxContainer.new()
	_lb_rows.add_theme_constant_override("separation", int(round(6.0 * _s)))
	box.add_child(_lb_rows)
	box.add_child(_make_button("BACK", 22, Vector2(280, 52), func() -> void: _on_leaderboard_back()))
	_refresh_leaderboard_rows()


func _on_leaderboard_back() -> void:
	if _lb_return_to == "results":
		show_results(_results_data)
	else:
		show_menu()


func _refresh_leaderboard_rows() -> void:
	if _lb_rows == null:
		return
	for child in _lb_rows.get_children():
		child.queue_free()
	_lb_empty.visible = _lb_entries.is_empty()
	for i in range(_lb_entries.size()):
		var e: Dictionary = _lb_entries[i]
		var row := _make_label(
			"%d.   %d pts   —   Height %d" % [i + 1, int(e["score"]), int(e["height"])],
			24, _lb_rows
		)
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if i == _lb_highlight:
			row.add_theme_color_override("font_color", GameConfig.PERFECT_TEXT_COLOR)
			# 13 Dec fix: the star glyph is not in the default font (tofu box in
			# the final play-test); "*" renders everywhere.
			row.text += "   * BEST"


# ---------------------------------------------------------------- settings

func _build_settings(parent: Control) -> void:
	var screen := _screen_root(parent, 0.45)
	_settings_screen = screen
	var box := _center_panel(screen, 520.0)
	var title := _make_label("SETTINGS", 40, box)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var s: SettingsManager = settings if settings != null else SettingsManager.new()
	# Each volume row is vertical (label above, slider + value below):
	# a single HBox of label + slider + value is ~400 screen px wide,
	# wider than the capped mobile panel (~315 px inside), so it would
	# overflow off-screen on a portrait phone.
	_music_value = null
	_sfx_value = null
	var music_lab := _make_label("Music", 22, box)
	_music_slider = _make_volume_slider(s.music_volume, func(v: float) -> void:
		settings.set_music_volume(int(v))
		_music_value.text = "%d%%" % settings.music_volume
		settings.save()
		settings_changed.emit()
	)
	var music_row := HBoxContainer.new()
	music_row.add_theme_constant_override("separation", int(round(12.0 * _s)))
	box.add_child(music_row)
	music_row.add_child(_music_slider)
	_music_value = _make_label("%d%%" % s.music_volume, 22, music_row)
	_music_value.custom_minimum_size = Vector2(56.0 * _s, 0.0)
	var sfx_lab := _make_label("Sound effects", 22, box)
	_sfx_slider = _make_volume_slider(s.sfx_volume, func(v: float) -> void:
		settings.set_sfx_volume(int(v))
		_sfx_value.text = "%d%%" % settings.sfx_volume
		settings.save()
		settings_changed.emit()
	)
	var sfx_row := HBoxContainer.new()
	sfx_row.add_theme_constant_override("separation", int(round(12.0 * _s)))
	box.add_child(sfx_row)
	sfx_row.add_child(_sfx_slider)
	_sfx_value = _make_label("%d%%" % s.sfx_volume, 22, sfx_row)
	_sfx_value.custom_minimum_size = Vector2(56.0 * _s, 0.0)
	_music_mute = CheckButton.new()
	_music_mute.text = "Mute music"
	_music_mute.focus_mode = Control.FOCUS_NONE
	_music_mute.add_theme_font_size_override("font_size", int(round(22.0 * _s)))
	_music_mute.button_pressed = s.music_muted
	_music_mute.toggled.connect(func(pressed: bool) -> void:
		settings.music_muted = pressed
		settings.save()
		settings_changed.emit()
	)
	box.add_child(_music_mute)
	_sfx_mute = CheckButton.new()
	_sfx_mute.text = "Mute sound effects"
	_sfx_mute.focus_mode = Control.FOCUS_NONE
	_sfx_mute.add_theme_font_size_override("font_size", int(round(22.0 * _s)))
	_sfx_mute.button_pressed = s.sfx_muted
	_sfx_mute.toggled.connect(func(pressed: bool) -> void:
		settings.sfx_muted = pressed
		settings.save()
		settings_changed.emit()
	)
	box.add_child(_sfx_mute)
	var note := _make_label("Music and sound effects play in-game. Volume and mute changes apply immediately.", 18, box)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Cap the min width at 80% of the canvas: the uncapped 460*_s
	# would force the panel wider than the capped mobile width.
	var vp_w3: float = get_viewport().get_visible_rect().size.x
	note.custom_minimum_size = Vector2(minf(460.0 * _s, vp_w3 * 0.80), 0.0)
	box.add_child(_make_button("BACK", 22, Vector2(280, 52), func() -> void: show_menu()))


func _make_volume_slider(value: int, on_changed: Callable) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = GameConfig.SETTINGS_VOLUME_MIN
	slider.max_value = GameConfig.SETTINGS_VOLUME_MAX
	slider.step = 1.0
	# Set the value BEFORE connecting: assigning .value emits
	# value_changed, and the handler touches the value label, which
	# is only created after this slider.
	slider.value = value
	slider.custom_minimum_size = Vector2(220.0 * _s, 40.0 * _s)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(on_changed)
	return slider


# ---------------------------------------------------------------- confirm

func _build_confirm(parent: Control) -> void:
	var screen := _screen_root(parent, 0.55)
	_confirm_screen = screen
	var box := _center_panel(screen, 480.0)
	var title := _make_label("ABANDON THIS RUN?", 32, box)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var msg := _make_label("Your current score and progress will be lost.", 22, box)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var vp_w4: float = get_viewport().get_visible_rect().size.x
	msg.custom_minimum_size = Vector2(minf(420.0 * _s, vp_w4 * 0.80), 0.0)
	box.add_child(_make_button("CANCEL", 22, Vector2(280, 52), func() -> void: confirm_cancelled.emit()))
	box.add_child(_make_button("CONFIRM", 22, Vector2(280, 52), func() -> void: confirm_accepted.emit()))


# ---------------------------------------------------------------- tutorial

func _build_tutorial(parent: Control) -> void:
	var overlay := Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.visible = false
	parent.add_child(overlay)
	_tutorial_overlay = overlay
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(0.88))
	# Half-width capped at 46% of the canvas: at _s=3 the uncapped
	# ±1080 would make the banner 2160 canvas units wide on a 1280
	# canvas and run far off-screen on a portrait phone.
	var vp_w2: float = get_viewport().get_visible_rect().size.x
	var half: float = minf(360.0 * _s, vp_w2 * 0.46)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -half
	panel.offset_right = half
	panel.offset_top = -158.0 * _s
	panel.offset_bottom = -16.0 * _s
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(round(16.0 * _s)))
	panel.add_child(row)
	_tutorial_label = _make_label("", 22, row)
	_tutorial_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tutorial_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tutorial_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tutorial_button = _make_button("SKIP", 20, Vector2(110, 48), func() -> void:
		if _tutorial_final:
			tutorial_done_requested.emit()
		else:
			tutorial_skip_requested.emit()
	)
	row.add_child(_tutorial_button)
	_set_tutorial_ui()


func _set_tutorial_ui() -> void:
	if _tutorial_label != null:
		_tutorial_label.text = _tutorial_text
	if _tutorial_button != null:
		_tutorial_button.text = "GOT IT!" if _tutorial_final else "SKIP"


# ---------------------------------------------------------------- public API

func setup(p_settings: SettingsManager) -> void:
	settings = p_settings


func hide_all() -> void:
	_current = ""
	_apply_visibility()


func show_menu() -> void:
	_current = "menu"
	_apply_visibility()
	_fade_in(_menu_screen)


func show_pause() -> void:
	_current = "pause"
	_apply_visibility()


func show_results(data: Dictionary) -> void:
	_results_data = data
	_current = "results"
	if _results_new_best != null:
		_results_new_best.visible = bool(data.get("new_best", false))
	if _results_score != null:
		_results_score.text = "Score: %d" % int(data.get("score", 0))
		_results_height.text = "Height: %d" % int(data.get("height", 0))
		_results_combo.text = "Best Combo: %d" % int(data.get("best_combo", 0))
		_results_perfects.text = "Perfect Placements: %d" % int(data.get("perfect_count", 0))
		var rank: int = int(data.get("leaderboard_index", -1))
		if rank >= 0:
			_results_rank.text = "Leaderboard: #%d" % (rank + 1)
		else:
			_results_rank.text = ""
	_apply_visibility()


func show_leaderboard(entries: Array[Dictionary], highlight: int = -1, return_to: String = "menu") -> void:
	_lb_entries = entries.duplicate()
	_lb_highlight = highlight
	_lb_return_to = return_to
	_current = "leaderboard"
	_refresh_leaderboard_rows()
	_apply_visibility()


func show_settings() -> void:
	_current = "settings"
	if settings != null:
		if _music_slider != null:
			_music_slider.value = settings.music_volume
			_music_value.text = "%d%%" % settings.music_volume
			_music_mute.button_pressed = settings.music_muted
		if _sfx_slider != null:
			_sfx_slider.value = settings.sfx_volume
			_sfx_value.text = "%d%%" % settings.sfx_volume
			_sfx_mute.button_pressed = settings.sfx_muted
	_apply_visibility()


func show_confirm(action: String, origin: String) -> void:
	_confirm_action = action
	_confirm_origin = origin
	if _confirm_screen != null:
		_confirm_screen.visible = true


func hide_confirm() -> void:
	if _confirm_screen != null:
		_confirm_screen.visible = false


func is_confirm_visible() -> bool:
	return _confirm_screen != null and _confirm_screen.visible


func confirm_action() -> String:
	return _confirm_action


func confirm_origin() -> String:
	return _confirm_origin


func show_tutorial_step(step: int, text: String, is_final: bool = false) -> void:
	_tutorial_step = step
	_tutorial_text = text
	_tutorial_final = is_final
	_tutorial_visible = true
	_set_tutorial_ui()
	if _tutorial_overlay != null:
		_tutorial_overlay.visible = true


func hide_tutorial() -> void:
	_tutorial_visible = false
	if _tutorial_overlay != null:
		_tutorial_overlay.visible = false


func is_tutorial_visible() -> bool:
	return _tutorial_overlay != null and _tutorial_overlay.visible


func current_screen() -> String:
	return _current


func _apply_visibility() -> void:
	if _menu_screen != null:
		_menu_screen.visible = _current == "menu"
		_pause_screen.visible = _current == "pause"
		_results_screen.visible = _current == "results"
		_leaderboard_screen.visible = _current == "leaderboard"
		_settings_screen.visible = _current == "settings"
	# The confirm dialog and tutorial overlay float above the current
	# screen and are managed separately — never hidden by a screen switch.
	# (The confirm dialog is hidden explicitly by hide_confirm().)


func _apply_state() -> void:
	match _current:
		"menu":
			_apply_visibility()
		"pause":
			_apply_visibility()
		"results":
			show_results(_results_data)
		"leaderboard":
			show_leaderboard(_lb_entries, _lb_highlight, _lb_return_to)
		"settings":
			show_settings()
		_:
			_apply_visibility()
	_set_tutorial_ui()
	if _tutorial_overlay != null:
		_tutorial_overlay.visible = _tutorial_visible


func _fade_in(screen: Control) -> void:
	if screen == null:
		return
	screen.modulate.a = 0.0
	var tween: Tween = create_tween()
	tween.tween_property(screen, "modulate:a", 1.0, 0.3)
