class_name Hud
extends CanvasLayer

## Stage 1 HUD, built entirely in code. Minimal: score, height, best,
## a RESTART button and the game-over panel. Stage 5: the game-over
## panel moved to Menus (results screen); the HUD gained a PAUSE button
## and a gameplay-visibility switch (hidden on the menu / results).
##
## Input safety: the root Control and every non-button child have
## mouse_filter IGNORE, so gameplay clicks/taps pass through to Main's
## _unhandled_input. Only the two Buttons (STOP) consume input — and a
## click on them can therefore never trigger a platform drop.
##
## LAYOUT SCALE (refinement, 7 Dec playtest): with stretch mode
## canvas_items + expand, a portrait phone (390x844) renders the canvas at
## a ~0.30 stretch scale, so the Stage 1 HUD fonts came out at ~10 screen
## px — unreadable. _s compensates: it is 1/stretch_scale, clamped to
## [1.0, 3.0], and multiplies every font size and offset at build time.
## Landscape desktop keeps _s = 1.0 (unchanged appearance). On resize /
## orientation change the HUD rebuilds if _s moved materially, preserving
## the displayed values and the game-over state.

signal restart_requested
signal slow_mo_requested
signal width_boost_requested
signal pause_requested

var _s: float = 1.0
var _vp_w: float = 1280.0

var _root: Control = null
var _score_label: Label
var _height_label: Label
var _best_label: Label
var _combo_label: Label
var _hint_label: Label
var _pause_button: Button

# Stage 3 announcement banner: a queued, timed banner at the top centre
# of the screen. Every special platform is announced here BEFORE the
# player can drop it (spawn -> banner), as are milestone / streak
# rewards and power-up activations. Announcements never pause gameplay
# and never overlap the play area; while one is showing, later ones wait
# in the queue (2.5 s each). The banner text is two short lines so it
# fits even at the portrait layout scale (font 24*_s, lines <= ~28 chars).
# The panel's mouse_filter is IGNORE so clicks on the banner still drop.
var _announce_panel: Panel
var _announce_label: Label
var _announce_queue: Array[Dictionary] = []
var _announce_current: Dictionary = {}
var _announce_timer: float = 0.0

# Stage 3 power-up buttons: top-right under RESTART, always visible,
# showing the current charge count and the key. A button at 0 charges is
# disabled (greyed) so a tap on it can never do anything — and a tap on
# any of these buttons is consumed by the Button itself (STOP), so it
# never reaches Main's drop handler. While Slow Motion is active its
# button shows the seconds remaining instead of the charge count.
var _slow_mo_button: Button
var _width_button: Button
var _slow_mo_count: int = 0
var _width_count: int = 0
var _slow_mo_active: bool = false
var _slow_mo_time_left: float = 0.0
var _slow_mo_text: String = ""
var _width_text: String = ""

# Displayed values, kept across rebuilds.
var _score_val: int = 0
var _height_val: int = 0
var _best_val: int = 0
var _combo_streak_val: int = 0
var _combo_mult_val: float = 1.0
# Stage 5: the HUD (stats + power-up buttons + pause) is only shown
# during gameplay. The main menu and results screen have their own UI
# in Menus; the HUD must not show through behind them.
var _gameplay_visible: bool = true
# The bottom hint ("Click / Tap / Space to drop") is only needed until the
# first placement — after that it sits on top of the base platform while
# the tower is short, so Main hides it once the player has dropped once
# and shows it again on restart.
var _hint_visible: bool = true


func _ready() -> void:
	_s = _compute_layout_scale()
	_build()
	get_viewport().size_changed.connect(_on_size_changed)


func _process(delta: float) -> void:
	if _announce_timer > 0.0:
		_announce_timer -= delta
		if _announce_timer <= 0.0:
			_show_next_announcement()


func _on_size_changed() -> void:
	var new_s: float = _compute_layout_scale()
	if absf(new_s - _s) > 0.05:
		_s = new_s
		_build()


## 1/stretch_scale, clamped: 1.0 on landscape desktop (no change), up to
## 3.0 on a portrait phone (fonts ~31 screen px instead of ~10).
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


func _build() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
		_score_label = null
		_height_label = null
		_best_label = null
		_combo_label = null
		_hint_label = null
		_announce_panel = null
		_announce_label = null
		_slow_mo_button = null
		_width_button = null
		_pause_button = null

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.visible = _gameplay_visible
	add_child(root)
	_root = root
	_vp_w = get_viewport().get_visible_rect().size.x

	# Top-left stats.
	var stats := VBoxContainer.new()
	stats.position = Vector2(16.0 * _s, 12.0 * _s)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(stats)
	_score_label = _make_label("SCORE  %d" % _score_val, 34, stats)
	_height_label = _make_label("HEIGHT  %d" % _height_val, 24, stats)
	_best_label = _make_label("BEST  %d" % _best_val, 24, stats)
	_combo_label = _make_label(_combo_text(), 24, stats)
	_update_combo_color()

	# Stage 5 pause button, top-right to the LEFT of RESTART (RESTART
	# and the power-up buttons keep their Stage 3 positions). Touch-
	# sized, consumes its own click so it can never drop a platform.
	var pause_btn := Button.new()
	pause_btn.text = "PAUSE"
	pause_btn.focus_mode = Control.FOCUS_NONE
	pause_btn.add_theme_font_size_override("font_size", int(round(20.0 * _s)))
	pause_btn.anchor_left = 1.0
	pause_btn.anchor_right = 1.0
	pause_btn.offset_left = -256.0 * _s
	pause_btn.offset_top = 16.0 * _s
	pause_btn.offset_right = -146.0 * _s
	pause_btn.offset_bottom = 60.0 * _s
	pause_btn.pressed.connect(func() -> void: pause_requested.emit())
	root.add_child(pause_btn)
	_pause_button = pause_btn

	# Top-right restart button.
	var restart_btn := Button.new()
	restart_btn.text = "RESTART"
	restart_btn.focus_mode = Control.FOCUS_NONE
	restart_btn.add_theme_font_size_override("font_size", int(round(20.0 * _s)))
	restart_btn.anchor_left = 1.0
	restart_btn.anchor_right = 1.0
	restart_btn.offset_left = -136.0 * _s
	restart_btn.offset_top = 16.0 * _s
	restart_btn.offset_right = -16.0 * _s
	restart_btn.offset_bottom = 60.0 * _s
	restart_btn.pressed.connect(func() -> void: restart_requested.emit())
	root.add_child(restart_btn)

	# Stage 3 power-up buttons, top-right under RESTART. Wider than
	# RESTART (their labels carry a count and a key). Disabled at 0
	# charges; the Button consumes the click, so it can never drop.
	_slow_mo_button = _make_powerup_button(72.0, func() -> void: slow_mo_requested.emit())
	root.add_child(_slow_mo_button)
	_width_button = _make_powerup_button(128.0, func() -> void: width_boost_requested.emit())
	root.add_child(_width_button)
	_refresh_powerup_buttons()

	# Stage 3 announcement banner, top centre, below the stats block
	# (y 150*_s clears it at both layout scales and stays above the
	# moving platform's band). A Panel with a dark translucent stylebox
	# behind a centred two-line label; sized to the text in
	# _layout_announce(). mouse_filter IGNORE: the banner must never eat
	# a drop click. Hidden until the first announcement.
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.18, 0.62)
	style.set_corner_radius_all(int(round(10.0 * _s)))
	style.content_margin_left = 28.0 * _s
	style.content_margin_right = 28.0 * _s
	style.content_margin_top = 10.0 * _s
	style.content_margin_bottom = 10.0 * _s
	_announce_panel = Panel.new()
	_announce_panel.add_theme_stylebox_override("panel", style)
	_announce_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_announce_panel.visible = false
	root.add_child(_announce_panel)
	_announce_label = _make_label("", 24, _announce_panel)
	_announce_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not _announce_current.is_empty():
		_announce_label.text = String(_announce_current["text"])
		_announce_label.add_theme_color_override("font_color", _announce_current["color"])
		_announce_panel.visible = true
		_layout_announce()

	# Bottom hint.
	var hint := Label.new()
	hint.text = "Click / Tap / Space to drop"
	hint.visible = _hint_visible
	_hint_label = hint
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", int(round(20.0 * _s)))
	hint.add_theme_color_override("font_color", GameConfig.TEXT_COLOR)
	hint.add_theme_color_override("font_outline_color", GameConfig.TEXT_SHADOW)
	hint.add_theme_constant_override("outline_size", int(round(5.0 * _s)))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.anchor_left = 0.5
	hint.anchor_right = 0.5
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = -220.0 * _s
	hint.offset_right = 220.0 * _s
	hint.offset_top = -44.0 * _s
	hint.offset_bottom = -14.0 * _s
	root.add_child(hint)


func _make_label(text: String, font_size: int, parent: Control) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", int(round(float(font_size) * _s)))
	label.add_theme_color_override("font_color", GameConfig.TEXT_COLOR)
	label.add_theme_color_override("font_outline_color", GameConfig.TEXT_SHADOW)
	label.add_theme_constant_override("outline_size", int(round(6.0 * _s)))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func set_score(value: int) -> void:
	_score_val = value
	if _score_label != null:
		_score_label.text = "SCORE  %d" % value


func set_height(value: int) -> void:
	_height_val = value
	if _height_label != null:
		_height_label.text = "HEIGHT  %d" % value


func set_best(value: int) -> void:
	_best_val = value
	if _best_label != null:
		_best_label.text = "BEST  %d" % value


## Stage 2 combo display: "COMBO  x2 (5)" while a streak is live, "COMBO  —"
## when no combo is active. A hot streak (3+, multiplier above x1) shows
## in gold so it reads as a reward, not just another number.
func set_combo(streak: int, multiplier: float) -> void:
	_combo_streak_val = streak
	_combo_mult_val = multiplier
	if _combo_label != null:
		_combo_label.text = _combo_text()
		_update_combo_color()


func _combo_text() -> String:
	if _combo_streak_val <= 0:
		return "COMBO  —"
	return "COMBO  x" + StackMath.format_multiplier(_combo_mult_val) + " (%d)" % _combo_streak_val


func _update_combo_color() -> void:
	if _combo_label == null:
		return
	var col: Color = GameConfig.PERFECT_TEXT_COLOR if _combo_streak_val >= GameConfig.COMBO_HOT_MIN else GameConfig.TEXT_COLOR
	_combo_label.add_theme_color_override("font_color", col)


## Stage 3: queue an announcement (special spawn, milestone, streak
## reward, power-up activation). If nothing is showing, it appears
## immediately; otherwise it waits its turn (2.5 s each).
func announce(text: String, color: Color) -> void:
	_announce_queue.append({"text": text, "color": color})
	if _announce_timer <= 0.0 and _announce_current.is_empty():
		_show_next_announcement()


## Stage 3: clear the banner and its queue (on restart — an announcement
## queued in the old run must not pop up in the new one).
func clear_announcements() -> void:
	_announce_queue.clear()
	_announce_current = {}
	_announce_timer = 0.0
	if _announce_panel != null:
		_announce_panel.visible = false


func _show_next_announcement() -> void:
	if _announce_queue.is_empty():
		_announce_current = {}
		_announce_timer = 0.0
		if _announce_panel != null:
			_announce_panel.visible = false
		return
	_announce_current = _announce_queue.pop_front()
	if _announce_label != null:
		_announce_label.text = String(_announce_current["text"])
		_announce_label.add_theme_color_override("font_color", _announce_current["color"])
	if _announce_panel != null:
		_announce_panel.visible = true
		_layout_announce()
	_announce_timer = GameConfig.ANNOUNCE_LIFE


## Size the banner to its text and centre it horizontally. The label is
## two short lines (see announce call sites); the panel wraps it with
## padding. Called whenever the text changes and on rebuild.
func _layout_announce() -> void:
	if _announce_panel == null or _announce_label == null:
		return
	var text_size: Vector2 = _announce_label.get_minimum_size()
	var pad := Vector2(28.0 * _s, 10.0 * _s)
	var panel_size := text_size + pad * 2.0
	_announce_panel.size = panel_size
	_announce_panel.position = Vector2((_vp_w - panel_size.x) * 0.5, 150.0 * _s)
	_announce_label.position = pad
	_announce_label.size = text_size


## Stage 3: refresh the power-up buttons from the current inventory.
## Called by Main whenever the inventory changes and every frame while
## Slow Motion is active (the countdown ticks). Text is only rewritten
## when it actually changed, so the per-frame call is cheap.
func set_powerups(slow: int, width: int, slow_active: bool, slow_time_left: float) -> void:
	_slow_mo_count = slow
	_width_count = width
	_slow_mo_active = slow_active
	_slow_mo_time_left = slow_time_left
	_refresh_powerup_buttons()


func _refresh_powerup_buttons() -> void:
	var slow_text: String
	if _slow_mo_active:
		slow_text = "SLOW-MO  %ds" % int(ceil(_slow_mo_time_left))
	else:
		slow_text = "SLOW-MO  x%d  (Q)" % _slow_mo_count
	var width_text: String = "WIDTH+  x%d  (E)" % _width_count
	if slow_text != _slow_mo_text and _slow_mo_button != null:
		_slow_mo_text = slow_text
		_slow_mo_button.text = slow_text
	if width_text != _width_text and _width_button != null:
		_width_text = width_text
		_width_button.text = width_text
	if _slow_mo_button != null:
		_slow_mo_button.disabled = _slow_mo_count <= 0 or _slow_mo_active
	if _width_button != null:
		_width_button.disabled = _width_count <= 0


func _make_powerup_button(top_y: float, on_pressed: Callable) -> Button:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", int(round(20.0 * _s)))
	# 13 Dec fix: at 0 charges these buttons are disabled, and the
	# default disabled font colour is grey-blue on the blue button —
	# near-invisible at desktop widths (read as blank rectangles in
	# the final play-test). Keep the label clearly readable while
	# still looking dimmer than an enabled button.
	btn.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.88, 0.94, 1.0, 0.92))
	btn.anchor_left = 1.0
	btn.anchor_right = 1.0
	btn.offset_left = -206.0 * _s
	btn.offset_top = top_y * _s
	btn.offset_right = -16.0 * _s
	btn.offset_bottom = (top_y + 44.0) * _s
	btn.pressed.connect(on_pressed)
	return btn


## Stage 5: show or hide the whole in-game HUD. Hidden on the main
## menu and the results screen (Menus owns those); visible during
## gameplay, the tutorial and the pause menu behind it.
func set_gameplay_visible(value: bool) -> void:
	_gameplay_visible = value
	if _root != null:
		_root.visible = value


func show_game_over(score: int, height: int, best: int, is_new_best: bool, best_combo: int = 0) -> void:
	# Stage 5: the results screen in Menus replaced this panel. Kept
	# as a no-op so older callers fail loudly nowhere; Main now calls
	# Menus.show_results() instead.
	pass


func hide_game_over() -> void:
	pass


func hide_hint() -> void:
	_hint_visible = false
	if _hint_label != null:
		_hint_label.visible = false


func show_hint() -> void:
	_hint_visible = true
	if _hint_label != null:
		_hint_label.visible = true
