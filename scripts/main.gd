extends Node2D

## SKY STACKERS — Stage 5 root. Owns the game state machine, all input,
## and the wiring between StackController, HUD, Menus, camera and
## persistence. Gameplay logic lives in StackController; placement math
## in StackMath; power-up inventory in PowerUpManager; leaderboard and
## settings rules in Leaderboard / SettingsManager; every menu screen
## in Menus; this node only coordinates.
##
## States (PLAYING=0 and GAME_OVER=1 keep their Stage 1-4 values so the
## headless tests' state assertions still hold; MENU and PAUSED were
## appended, never inserted):
##   MENU — main menu over the animated Sky World, World hidden.
##   PLAYING — live run (tutorial overlay may be up on top of it).
##   PAUSED — tree paused: platform, sky, camera, power-up timers all
##     frozen; only the Menus layer (process_mode ALWAYS) runs.
##   GAME_OVER — run ended; results screen shows after the delay.
##
## Input rules (brief §21, Stage 5):
## - Click / tap / Space / Enter drops exactly one platform (150 ms
##   debounce). HUD/Menu buttons consume their own clicks, so they can
##   never drop a platform (drops arrive via _unhandled_input, which
##   GUI-consumed events never reach).
## - Q activates Slow Motion, E activates Width Boost — manual only,
##   only while PLAYING and unpaused.
## - Esc pauses (desktop); the pause menu's Esc handling lives in
##   Menus, because Main is frozen while the tree is paused.
## - R / RESTART / Main Menu during an ACTIVE run ask the abandon
##   confirmation first; from the results screen they are immediate.
## - Pause disables gameplay inputs: _try_drop refuses while paused.

enum State { PLAYING, GAME_OVER, MENU, PAUSED }

const TUTORIAL_TEXT_STEP0: String = "Tap / Click / Space to drop the moving platform onto the tower."
const TUTORIAL_TEXT_STEP1: String = "PERFECT! Land it dead-centre for bonus points and a combo — a Perfect keeps the full width."
const TUTORIAL_TEXT_STEP1_TIP: String = "Close! Aim for dead-centre — a Perfect keeps the full width. Try again, or Skip."
const TUTORIAL_TEXT_STEP2: String = "Overhang gets CUT AWAY and the tower narrows. Land one to see it happen."
const TUTORIAL_TEXT_DONE: String = "You're ready! Build high — good luck!"

@onready var controller: StackController = $World/StackController
@onready var camera: CameraController = $Camera2D
@onready var hud: Hud = $HUD
@onready var menus: Menus = $Menus
@onready var sky_world: SkyWorld = $SkyWorld
@onready var audio: AudioManager = $AudioManager

var state: int = State.MENU
var best_score: int = 0
var best_height: int = 0
var best_combo_alltime: int = 0
var settings: SettingsManager = null
var leaderboard: Leaderboard = null
# True once this run has beaten the previous best score. Needed because
# the best is now updated LIVE on placement (see _on_placed), so by game
# over the running score already equals the best — `score > best_score`
# can no longer tell whether a record was set during this run.
var _new_best_this_run: bool = false

var _last_drop_msec: int = -10000
var _game_over_panel_delay: float = -1.0
var _pending_game_over: Dictionary = {}
# Stage 3: grants announced by the controller's milestone/streak signals
# arrive just before the `placed` signal for the same placement, so the
# handlers stash them here and _on_placed turns them into float texts at
# the placement position (the signals themselves carry no position).
var _pending_milestone: Dictionary = {}
var _pending_streak: Dictionary = {}

# Stage 5: tutorial state. _tutorial_seen persists in user:// (old
# saves without the flag count as not-seen). The overlay only ever
# shows during PLAYING, on top of real gameplay.
var _tutorial_seen: bool = false
var _tutorial_active: bool = false
var _tutorial_step: int = 0
var _tutorial_nonperfect: int = 0
var _tutorial_step_placements: int = 0


func _ready() -> void:
	var saved: Dictionary = SaveManager.load_best()
	best_score = int(saved["best_score"])
	best_height = int(saved["best_height"])
	best_combo_alltime = int(saved["best_combo"])
	_tutorial_seen = bool(SaveManager.load_progress().get("tutorial_seen", false))
	settings = SettingsManager.load_settings()
	leaderboard = Leaderboard.load_leaderboard()
	# Stage 6: apply the persisted music/SFX volumes to the real
	# audio buses at boot (nothing plays yet — music starts on the
	# first PLAY gesture, per the browser autoplay rule).
	audio.apply_settings(settings)
	menus.setup(settings)
	hud.set_best(best_score)
	hud.set_score(0)
	hud.set_height(0)
	hud.set_combo(0, 1.0)
	hud.set_powerups(0, 0, false, 0.0)
	controller.placed.connect(_on_placed)
	controller.game_over.connect(_on_game_over)
	controller.special_spawned.connect(_on_special_spawned)
	controller.milestone_reached.connect(_on_milestone_reached)
	controller.streak_reward.connect(_on_streak_reward)
	controller.powerup_activated.connect(_on_powerup_activated)
	hud.restart_requested.connect(_on_restart_requested)
	hud.slow_mo_requested.connect(_on_slow_mo_requested)
	hud.width_boost_requested.connect(_on_width_boost_requested)
	hud.pause_requested.connect(_on_pause_requested)
	menus.play_requested.connect(_on_play_requested)
	menus.how_to_requested.connect(_on_how_to_requested)
	menus.leaderboard_requested.connect(_on_menu_leaderboard_requested)
	menus.settings_requested.connect(_on_settings_requested)
	menus.resume_requested.connect(_on_resume_requested)
	menus.restart_requested.connect(_on_restart_requested)
	menus.main_menu_requested.connect(_on_main_menu_requested)
	menus.play_again_requested.connect(_on_play_again_requested)
	menus.results_leaderboard_requested.connect(_on_results_leaderboard_requested)
	menus.tutorial_skip_requested.connect(_on_tutorial_skip)
	menus.tutorial_done_requested.connect(_on_tutorial_skip)
	menus.confirm_accepted.connect(_on_confirm_accepted)
	menus.confirm_cancelled.connect(_on_confirm_cancelled)
	menus.settings_changed.connect(_on_settings_changed)
	# Boot to the main menu (Stage 5): the tower stays hidden behind
	# it (the menu draws its own mini tower) and the Sky World animates
	# behind the title.
	state = State.MENU
	$World.visible = false
	hud.set_gameplay_visible(false)
	menus.show_menu()
	_update_camera_target()
	camera.snap_to_target()


func _process(delta: float) -> void:
	_update_camera_target()
	# Stage 4: the sky phase follows the tower height (day -> sunset ->
	# twilight -> night). The SkyWorld reads the camera itself; Main only
	# hands it the height.
	sky_world.set_height(controller.height)
	# Stage 3: keep the power-up buttons current every frame — this is
	# what ticks the Slow Motion countdown on its button (the HUD only
	# rewrites a button's text when it actually changed).
	hud.set_powerups(
		controller.powerups.slow_mo_count,
		controller.powerups.width_count,
		controller.powerups.slow_mo_active(),
		controller.powerups.slow_mo_time_left
	)
	if _game_over_panel_delay >= 0.0:
		_game_over_panel_delay -= delta
		if _game_over_panel_delay <= 0.0:
			_game_over_panel_delay = -1.0
			_show_game_over_panel()


func _draw() -> void:
	# Ground strip below the base platform (world y=0 is the ground line),
	# with a lighter top edge so it reads as a grassy hill against the sky.
	var ground := Rect2(
		GameConfig.PLAY_MIN_X - 60.0, 0.0,
		GameConfig.PLAY_MAX_X - GameConfig.PLAY_MIN_X + 120.0, 60.0
	)
	draw_rect(ground, GameConfig.GROUND_COLOR)
	draw_rect(
		Rect2(ground.position, Vector2(ground.size.x, 6.0)),
		GameConfig.GROUND_COLOR.lightened(0.25)
	)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_try_drop()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_try_drop()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		match k.keycode:
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				if state == State.PLAYING:
					_try_drop()
				elif state == State.GAME_OVER:
					_restart()
				elif state == State.MENU:
					start_game(false)
			KEY_Q:
				# Stage 3: manual Slow Motion activation (Q). Only while
				# playing and unpaused; the controller refuses (no charge
				# spent) with no charges, while Slow Motion is already
				# active, or when the round is over.
				if state == State.PLAYING and not get_tree().paused:
					controller.activate_slow_mo()
			KEY_E:
				# Stage 3: manual Width Boost activation (E). Only while
				# playing and unpaused; the controller refuses (no charge
				# spent) with no charges, when the round is over, or when
				# the active platform is already at max width.
				if state == State.PLAYING and not get_tree().paused:
					controller.activate_width_boost()
			KEY_ESCAPE:
				# Esc pauses from a live run. Esc while PAUSED is owned
				# by Menus (Main is frozen by the pause, so it never sees
				# the key); Esc on the menu / results does nothing.
				if state == State.PLAYING:
					pause_game()
			KEY_R:
				# R during an active run asks the abandon confirmation
				# (same as the RESTART button); after game over it is
				# immediate. Ignored on the menu and while paused.
				if state == State.PLAYING:
					_request_restart()
				elif state == State.GAME_OVER:
					_restart()


## Single guarded drop entry point. Public so headless tests can drive the
## real input path (including the debounce) instead of poking internals.
func _try_drop() -> void:
	if state != State.PLAYING:
		return
	if get_tree().paused:
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_drop_msec < GameConfig.INPUT_DEBOUNCE_MS:
		return
	_last_drop_msec = now
	controller.drop_active_platform()


# ------------------------------------------------------------------ runs

## Begin a fresh run from the main menu. Shows the first-time tutorial
## unless it was already completed (old saves count as not-seen).
## force_tutorial replays it on demand (HOW TO PLAY).
func start_game(force_tutorial: bool) -> void:
	_begin_run(true, force_tutorial)


## Shared fresh-run setup: new tower, clean HUD, menus hidden, camera
## snapped to the base. Also unpauses (called from the confirm dialog
## and from game over, both of which may leave the tree paused).
func _begin_run(from_menu: bool, force_tutorial: bool) -> void:
	get_tree().paused = false
	# Stage 6: music starts here — every path into a run is a user
	# gesture (PLAY click / Space / Enter / PLAY AGAIN / confirm), so
	# the browser audio context is allowed to start. Idempotent: a
	# restart mid-session only unpauses the already-playing track.
	audio.start_music()
	controller.restart()
	state = State.PLAYING
	_new_best_this_run = false
	_game_over_panel_delay = -1.0
	_pending_game_over = {}
	_pending_milestone = {}
	_pending_streak = {}
	_tutorial_active = false
	menus.hide_all()
	menus.hide_confirm()
	menus.hide_tutorial()
	$World.visible = true
	hud.set_gameplay_visible(true)
	hud.clear_announcements()
	hud.set_score(0)
	hud.set_height(0)
	hud.set_best(best_score)
	hud.set_combo(0, 1.0)
	# Stage 3: the inventory persists across restarts (a restart must not
	# wipe earned charges), so the buttons are re-shown from the kept
	# counts — the per-frame _process call would do this anyway, but
	# doing it here makes the restart state explicit.
	hud.set_powerups(controller.powerups.slow_mo_count, controller.powerups.width_count, false, 0.0)
	hud.show_hint()
	_update_camera_target()
	camera.snap_to_target()
	if force_tutorial or not _tutorial_seen:
		_start_tutorial()


## In-game restart (R / RESTART button / PLAY AGAIN): immediate only
## when called directly — the button and key paths go through
## _request_restart() first, which asks the abandon confirmation while
## a run is live. No tutorial on a restart.
func _restart() -> void:
	_begin_run(false, false)


## Back to the main menu: unpause, reset the tower, hide the HUD, show
## the menu over the animated Sky World. The tower stays hidden behind
## the menu until the next run.
func _to_menu() -> void:
	get_tree().paused = false
	state = State.MENU
	_tutorial_active = false
	_game_over_panel_delay = -1.0
	_pending_game_over = {}
	controller.restart()
	menus.hide_confirm()
	menus.hide_tutorial()
	menus.show_menu()
	$World.visible = false
	hud.set_gameplay_visible(false)
	hud.clear_announcements()
	_update_camera_target()
	camera.snap_to_target()


# ------------------------------------------------------------------ pause

## Freeze everything: the tree pause stops the controller (platform
## movement + Slow Motion timer), the sky animation, the camera and
## Main itself. Only the Menus layer (ALWAYS) keeps running, so the
## pause menu stays interactive.
func pause_game() -> void:
	if state != State.PLAYING:
		return
	if menus.is_confirm_visible():
		return
	state = State.PAUSED
	get_tree().paused = true
	# Stage 6: Godot does not pause audio on tree pause by itself —
	# pause the music stream explicitly, and resume it in resume_game.
	audio.set_music_paused(true)
	menus.show_pause()


func resume_game() -> void:
	if state != State.PAUSED:
		return
	if menus.is_confirm_visible():
		return
	get_tree().paused = false
	state = State.PLAYING
	audio.set_music_paused(false)
	menus.hide_all()


# ------------------------------------------------------- abandon confirm

## Restart / Main Menu during a live run (or from the pause menu) asks
## first. The dialog freezes the game too: from the HUD it pauses the
## tree, from the pause menu the tree is already paused. After game
## over there is no confirmation — the caller restarts immediately.
func _request_restart() -> void:
	if state == State.GAME_OVER:
		_restart()
		return
	if state != State.PLAYING and state != State.PAUSED:
		return
	_show_confirm("restart")


func _request_main_menu() -> void:
	if state == State.GAME_OVER:
		_to_menu()
		return
	if state != State.PLAYING and state != State.PAUSED:
		return
	_show_confirm("menu")


func _show_confirm(action: String) -> void:
	var origin: String = "pause" if state == State.PAUSED else "hud"
	if origin == "hud":
		get_tree().paused = true
		# Stage 6: the dialog pauses the tree, so pause the music too
		# (from the pause menu it is already paused).
		audio.set_music_paused(true)
	menus.show_confirm(action, origin)


func _on_confirm_accepted() -> void:
	var action: String = menus.confirm_action()
	menus.hide_confirm()
	get_tree().paused = false
	# Stage 6: the music was paused for the dialog — restart (via
	# _begin_run) unpauses it, and Main Menu keeps it playing.
	audio.set_music_paused(false)
	if action == "restart":
		_restart()
	elif action == "menu":
		_to_menu()


func _on_confirm_cancelled() -> void:
	var origin: String = menus.confirm_origin()
	menus.hide_confirm()
	if origin == "hud":
		# Back to the live run: unpause, state was never changed.
		get_tree().paused = false
		audio.set_music_paused(false)
	# From the pause menu the tree stays paused and the pause menu is
	# still showing underneath the (now hidden) dialog.


# ---------------------------------------------------------------- tutorial

func _start_tutorial() -> void:
	_tutorial_active = true
	_tutorial_step = 0
	_tutorial_nonperfect = 0
	_tutorial_step_placements = 0
	# The tutorial banner sits at the bottom of the screen, exactly
	# where the drop hint lives — hide the hint while it is up, or the
	# two texts print on top of each other.
	hud.hide_hint()
	menus.show_tutorial_step(0, TUTORIAL_TEXT_STEP0)


func _set_tutorial_step(step: int, text: String) -> void:
	_tutorial_step = step
	_tutorial_nonperfect = 0
	_tutorial_step_placements = 0
	menus.show_tutorial_step(step, text)


## Advance the tutorial from a real placement. Every step has a
## fallback so it can never stall: step 1 (Perfect) advances after 2
## non-Perfect placements, step 2 (overhang cut) after 2 placements
## without a cut.
func _advance_tutorial(grade: int) -> void:
	if not _tutorial_active:
		return
	match _tutorial_step:
		0:
			# Any first placement proves the drop: move on.
			_set_tutorial_step(1, TUTORIAL_TEXT_STEP1)
		1:
			if grade == StackMath.Grade.PERFECT:
				_set_tutorial_step(2, TUTORIAL_TEXT_STEP2)
			else:
				_tutorial_nonperfect += 1
				if _tutorial_nonperfect >= GameConfig.TUTORIAL_FALLBACK_PLACEMENTS:
					_set_tutorial_step(2, TUTORIAL_TEXT_STEP2)
				elif _tutorial_nonperfect == 1:
					menus.show_tutorial_step(1, TUTORIAL_TEXT_STEP1_TIP)
		2:
			if grade != StackMath.Grade.PERFECT:
				# A Good/Normal placement cut an overhang: lesson seen.
				_finish_tutorial()
			else:
				_tutorial_step_placements += 1
				if _tutorial_step_placements >= GameConfig.TUTORIAL_FALLBACK_PLACEMENTS:
					_finish_tutorial()


func _finish_tutorial() -> void:
	_tutorial_active = false
	_complete_tutorial_seen()
	menus.show_tutorial_step(3, TUTORIAL_TEXT_DONE, true)


func _complete_tutorial_seen() -> void:
	if not _tutorial_seen:
		_tutorial_seen = true
		SaveManager.save_progress(true)


func _on_tutorial_skip() -> void:
	_tutorial_active = false
	_complete_tutorial_seen()
	menus.hide_tutorial()


# ------------------------------------------------------------ menu wiring

func _on_play_requested() -> void:
	start_game(false)


func _on_how_to_requested() -> void:
	start_game(true)


func _on_menu_leaderboard_requested() -> void:
	menus.show_leaderboard(leaderboard.top(), leaderboard.best_index(), "menu")


func _on_results_leaderboard_requested() -> void:
	menus.show_leaderboard(leaderboard.top(), leaderboard.best_index(), "results")


func _on_settings_requested() -> void:
	menus.show_settings()


## Stage 6: a settings-screen volume or mute changed — apply the new
## values to the audio buses at once (the screen already saved them).
func _on_settings_changed() -> void:
	audio.apply_settings(settings)


func _on_pause_requested() -> void:
	pause_game()


func _on_resume_requested() -> void:
	resume_game()


func _on_main_menu_requested() -> void:
	_request_main_menu()


func _on_play_again_requested() -> void:
	# From the results screen: immediate, no confirmation (brief §15).
	_restart()


func _on_restart_requested() -> void:
	_request_restart()


func _on_slow_mo_requested() -> void:
	if state == State.PLAYING and not get_tree().paused:
		controller.activate_slow_mo()


func _on_width_boost_requested() -> void:
	if state == State.PLAYING and not get_tree().paused:
		controller.activate_width_boost()


func _on_placed(grade: int, points: int, at: Vector2) -> void:
	hud.set_score(controller.score)
	hud.set_height(controller.height)
	hud.set_combo(controller.combo_streak, controller.combo_multiplier())
	# Live best tracking (refinement, 8 Dec playtest): the best used to
	# update only on game over, so the HUD showed BEST 0 for a whole run
	# while the score climbed past it, then jumped to the final score.
	# The record is now updated the moment it is beaten — label, memory
	# AND the save file — so it reads correctly mid-run, survives an
	# in-game restart, and survives a full browser refresh mid-run.
	var record_changed: bool = false
	if controller.score > best_score:
		best_score = controller.score
		_new_best_this_run = true
		hud.set_best(best_score)
		record_changed = true
	if controller.height > best_height:
		best_height = controller.height
		record_changed = true
	if controller.best_combo > best_combo_alltime:
		best_combo_alltime = controller.best_combo
		record_changed = true
	if record_changed:
		SaveManager.save_best(best_score, best_height, best_combo_alltime)
	# Grade feedback: Perfect is biggest and lingers longest, Normal is
	# smallest and briefest — size + duration + colour together make the
	# grades read at a glance without interrupting gameplay. A Perfect on
	# a hot combo prints its multiplier and reads bigger and longer, so a
	# high streak feels rewarding instead of identical to the first
	# Perfect.
	var col: Color = StackMath.grade_color(grade)
	var font_size: int = GameConfig.FLOAT_NORMAL_FONT
	var life: float = GameConfig.FLOAT_NORMAL_LIFE
	var text: String = "+%d  %s" % [points, StackMath.grade_name(grade)]
	if grade == StackMath.Grade.PERFECT:
		if controller.combo_multiplier() > GameConfig.COMBO_MULT_X1:
			font_size = GameConfig.FLOAT_PERFECT_COMBO_FONT
			life = GameConfig.FLOAT_PERFECT_COMBO_LIFE
			text = "+%d  %s  x%s" % [points, StackMath.grade_name(grade), StackMath.format_multiplier(controller.combo_multiplier())]
		else:
			font_size = GameConfig.FLOAT_PERFECT_FONT
			life = GameConfig.FLOAT_PERFECT_LIFE
	elif grade == StackMath.Grade.GOOD:
		font_size = GameConfig.FLOAT_GOOD_FONT
		life = GameConfig.FLOAT_GOOD_LIFE
	var ft := FloatText.new()
	ft.setup(text, col, font_size, life)
	ft.position = at + Vector2(0.0, -44.0)
	$World.add_child(ft)
	# Stage 3 bonus float: a special platform's flat bonus is shown as
	# its own line above the grade float, so the player sees exactly
	# what the Golden/Speed platform paid (e.g. "+500 GOLDEN BONUS").
	if controller.last_placed_bonus > 0:
		var bonus_text: String = "+%d  %s BONUS" % [
			controller.last_placed_bonus,
			"GOLDEN" if controller.last_placed_special == StackMath.Special.GOLDEN else "SPEED",
		]
		var bt := FloatText.new()
		bt.setup(bonus_text, GameConfig.GOLDEN_COLOR if controller.last_placed_special == StackMath.Special.GOLDEN else GameConfig.SPEED_COLOR, GameConfig.FLOAT_GOOD_FONT, GameConfig.FLOAT_GOOD_LIFE)
		bt.position = at + Vector2(0.0, -88.0)
		$World.add_child(bt)
	# Stage 3 grant floats: milestone points and cap-overflow streak
	# points are extra score on top of the placement, shown as their own
	# lines so the reward is visible at the moment it is earned.
	if int(_pending_milestone.get("points", 0)) > 0:
		var mt := FloatText.new()
		mt.setup("+%d  MILESTONE!" % int(_pending_milestone["points"]), GameConfig.PERFECT_TEXT_COLOR, GameConfig.FLOAT_GOOD_FONT, GameConfig.FLOAT_GOOD_LIFE)
		mt.position = at + Vector2(0.0, -120.0)
		$World.add_child(mt)
	if int(_pending_streak.get("points", 0)) > 0:
		var st := FloatText.new()
		st.setup("+%d  STREAK BONUS!" % int(_pending_streak["points"]), GameConfig.PERFECT_TEXT_COLOR, GameConfig.FLOAT_GOOD_FONT, GameConfig.FLOAT_GOOD_LIFE)
		st.position = at + Vector2(0.0, -120.0)
		$World.add_child(st)
	_pending_milestone = {}
	_pending_streak = {}
	# Stage 6 audio: one cue per placement event, each distinct.
	# Perfect = chime (+ rising combo run from streak 3); Good/Normal
	# = low thock; any cut-away overhang = falling whistle; a special
	# platform's bonus = its own sparkle / whoosh on top.
	if grade == StackMath.Grade.PERFECT:
		audio.play_perfect()
		if controller.combo_streak >= 3:
			audio.play_combo(controller.combo_streak)
	else:
		audio.play_place()
	if controller.last_cut_count > 0:
		audio.play_fall()
	if controller.last_placed_bonus > 0:
		if controller.last_placed_special == StackMath.Special.GOLDEN:
			audio.play_golden()
		elif controller.last_placed_special == StackMath.Special.SPEED:
			audio.play_speed()
	# The drop hint has served its purpose once the first platform lands.
	if controller.height == 1:
		hud.hide_hint()
	# Stage 5: the tutorial watches real placements.
	_advance_tutorial(grade)


## Stage 3: a special platform has spawned. Announced BEFORE the player
## can drop it — the signal fires at spawn, never after — with the
## effect in the text itself (first-time explainer on the announcement),
## the platform's own colour and icon doing the rest.
func _on_special_spawned(kind: int) -> void:
	if kind == StackMath.Special.GOLDEN:
		hud.announce("GOLDEN PLATFORM!\nLand it for +500 bonus", GameConfig.GOLDEN_COLOR)
	elif kind == StackMath.Special.SPEED:
		hud.announce("SPEED PLATFORM!\n1.6x faster - +200 bonus", GameConfig.SPEED_COLOR)


## Stage 3: a height milestone was reached (every 10 heights). The grant
## (charge and/or points) is announced with its exact contents, and the
## points part is stashed for _on_placed's float text.
func _on_milestone_reached(height: int, granted: Dictionary) -> void:
	_pending_milestone = granted
	var detail: String = PowerUpManager.describe_grant(granted)
	hud.announce("MILESTONE - HEIGHT %d!\n%s" % [height, detail], GameConfig.PERFECT_TEXT_COLOR)


## Stage 3: a Perfect-streak reward was earned (streak 5 / 8 / 12).
## Same pattern as milestones: announce now, float the points (if any)
## at the placement in _on_placed.
func _on_streak_reward(streak: int, granted: Dictionary) -> void:
	_pending_streak = granted
	var detail: String = PowerUpManager.describe_grant(granted)
	hud.announce("%d-PERFECT STREAK!\n%s" % [streak, detail], GameConfig.PERFECT_TEXT_COLOR)


## Stage 3: a power-up was activated (by key or by HUD button).
## Announced so the effect is unmistakable while it runs.
func _on_powerup_activated(kind: String) -> void:
	if kind == PowerUpManager.KIND_SLOW:
		hud.announce("SLOW MOTION!\nSpeed halved for 6 s", Color("#7EC8FF"))
		audio.play_slow_mo()
	elif kind == PowerUpManager.KIND_WIDTH:
		hud.announce("WIDTH BOOST!\nPlatform +40 px wider", Color("#7EC8FF"))
		audio.play_width_boost()


func _on_game_over(score: int, height: int) -> void:
	state = State.GAME_OVER
	_tutorial_active = false
	menus.hide_tutorial()
	# Stage 6: the tower collapse sound — the missed platform is
	# already falling away as this fires.
	audio.play_collapse()
	# The record was already updated live on placement, so `score >
	# best_score` is false by now whenever a record was set this run —
	# the flag (set in _on_placed) is what says NEW BEST!. The direct
	# comparison stays as a safety net for any path that skipped it.
	var is_new_best: bool = _new_best_this_run or score > best_score
	if score > best_score:
		best_score = score
	if height > best_height:
		best_height = height
	# All-time best combo persists across runs (old saves load it as 0).
	if controller.best_combo > best_combo_alltime:
		best_combo_alltime = controller.best_combo
	SaveManager.save_best(best_score, best_height, best_combo_alltime)
	hud.set_best(best_score)
	# Stage 5: record the run in the local Top 10 (0-score runs are
	# never recorded — see Leaderboard.add).
	var lb_index: int = leaderboard.add(score, height)
	if lb_index >= 0:
		leaderboard.save()
	_pending_game_over = {
		"score": score, "height": height,
		"best": best_score, "new_best": is_new_best,
		"best_combo": controller.best_combo,
		"perfect_count": controller.perfect_count,
		"leaderboard_index": lb_index,
	}
	# Let the missed platform start falling before the panel appears.
	_game_over_panel_delay = GameConfig.GAME_OVER_PANEL_DELAY


func _show_game_over_panel() -> void:
	hud.set_gameplay_visible(false)
	# Stage 6: a new personal best gets its fanfare as the results
	# screen appears (after the collapse sound has had its moment).
	if bool(_pending_game_over.get("new_best", false)):
		audio.play_fanfare()
	menus.show_results(_pending_game_over)


func _update_camera_target() -> void:
	camera.target_y = controller.tower_top_y() - GameConfig.CAMERA_LEAD_Y
	# Portrait layout: zoom the camera in so the platforms read at a usable
	# size (without zoom they shrink to ~85 px wide on a phone), and tell
	# the controller how much world width is visible so the moving platform
	# never sweeps off-screen. Landscape keeps zoom 1.0 and the full play
	# area — the clamp then changes nothing.
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var portrait: bool = vp_size.y > vp_size.x
	var zoom: float = GameConfig.PORTRAIT_ZOOM if portrait else 1.0
	camera.zoom = Vector2(zoom, zoom)
	var half_width: float = vp_size.x * 0.5 / zoom if portrait else 0.0
	controller.apply_visible_range(half_width)
