extends Node2D
## Clay prep: weigh, wedge, shape a ball, throw it on the wheel, seal it.
## Drawn with placeholder shapes. The rules live in clay_piece.gd.

const ClayPiece = preload("res://systems/pottery/clay_piece.gd")

enum Step { WEIGH, WEDGE, BALL, THROW, SEAL, DONE }

# --- Feel settings: change these after playtesting ---
## Pounds added or removed per second while a button is held.
const WEIGH_SPEED := 1.2
## How far to drag down for one wedging push, in pixels.
const WEDGE_DRAG := 150.0
## Seconds to wind up a full-strength throw.
const WIND_UP_TIME := 0.7
## Wheel turns per second.
const WHEEL_SPEED := 0.5
## Size of a 1 lb ball, in pixels.
const ONE_POUND_RADIUS := 110.0

const TABLE_Y := 800.0
const CENTER_X := 960.0
const WHEEL_RADIUS := 340.0

const TABLE_COLOR := Color("a9805a")
const CLAY_COLOR := Color("b5714d")
const WET_CLAY_COLOR := Color("96573a")
const DARK_COLOR := Color("5c3829")
const PALE_COLOR := Color("f3e4cf")
const METAL_COLOR := Color("8d8f94")
const HAND_COLOR := Color(1.0, 0.95, 0.88, 0.55)

const TITLES := {
	Step.WEIGH: "1 of 5: Weigh the clay",
	Step.WEDGE: "2 of 5: Wedge out the air",
	Step.BALL: "3 of 5: Pat it into a ball",
	Step.THROW: "4 of 5: Throw it on the wheel",
	Step.SEAL: "5 of 5: Seal the edge",
	Step.DONE: "Ready to center",
}

var piece: ClayPiece
var step := Step.WEIGH
var mouse := Vector2(CENTER_X, 500.0)
var holding := false

var push_start := 0.0
var push := 0.0
var push_counted := false
var roll := 0.0
var squish := 0.0

var wind_up := 0.0
var falling := false
var fall_y := 0.0
var fall_speed := 0.0
var throw_x := CENTER_X
var throw_message := ""

var wheel_on := false
var wheel_speed := 0.0
var spin := 0.0

@onready var title: Label = $UI/Title
@onready var hint: Label = $UI/Hint
@onready var readout: Label = $UI/Readout
@onready var add_button: Button = $UI/AddButton
@onready var remove_button: Button = $UI/RemoveButton
@onready var water_button: Button = $UI/WaterButton
@onready var wheel_button: Button = $UI/WheelButton
@onready var next_button: Button = $UI/NextButton
@onready var restart_button: Button = $UI/RestartButton


func _ready() -> void:
	next_button.pressed.connect(_on_next)
	restart_button.pressed.connect(restart)
	water_button.pressed.connect(func() -> void: piece.wet = true)
	wheel_button.pressed.connect(func() -> void: wheel_on = not wheel_on)
	restart()


func restart() -> void:
	piece = ClayPiece.new()
	wheel_on = false
	wheel_speed = 0.0
	spin = 0.0
	roll = 0.0
	throw_message = ""
	_go_to(Step.WEIGH)


func _go_to(new_step: Step) -> void:
	step = new_step
	holding = false
	push = 0.0
	push_counted = false
	wind_up = 0.0
	falling = false
	_update_ui()


func _on_next() -> void:
	if step == Step.WEIGH:
		piece.settle_weight()
	_go_to(step + 1 as Step)


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		mouse = event.position
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_release()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_press()


func _press() -> void:
	match step:
		Step.WEDGE:
			if _touching_clay():
				holding = true
				push_start = mouse.y
				push_counted = false
		Step.BALL:
			if _touching_clay() and not piece.is_ball():
				piece.pat((mouse - _clay_center()).angle())
				squish = 1.0
		Step.THROW:
			if not falling:
				holding = true
				throw_message = ""
		Step.SEAL:
			holding = true


func _release() -> void:
	if step == Step.THROW and holding:
		falling = true
		fall_y = _held_y()
		fall_speed = 600.0 + 2600.0 * wind_up
		throw_x = _held_x()
	holding = false


func _process(delta: float) -> void:
	squish = move_toward(squish, 0.0, delta * 6.0)
	wheel_speed = move_toward(wheel_speed, WHEEL_SPEED if wheel_on else 0.0, delta)
	spin += TAU * wheel_speed * delta

	match step:
		Step.WEIGH:
			if add_button.button_pressed:
				piece.add_weight(WEIGH_SPEED * delta)
			elif remove_button.button_pressed:
				piece.add_weight(-WEIGH_SPEED * delta)
		Step.WEDGE:
			_process_wedge(delta)
		Step.THROW:
			_process_throw(delta)
		Step.SEAL:
			if holding and _touching_base():
				piece.press_seal(wheel_speed * delta)
			if piece.is_sealed():
				wheel_on = false
				_go_to(Step.DONE)

	_update_ui()
	queue_redraw()


func _process_wedge(delta: float) -> void:
	if not holding:
		push = move_toward(push, 0.0, delta * 5.0)
		return
	# The clay follows the hands with a little weight behind it.
	var target := clampf((mouse.y - push_start) / WEDGE_DRAG, 0.0, 1.0)
	push = lerpf(push, target, 1.0 - exp(-14.0 * delta))
	if push > 0.9 and not push_counted:
		push_counted = true
		piece.wedge_push()
		roll += 0.7


func _process_throw(delta: float) -> void:
	if holding:
		wind_up = minf(wind_up + delta / WIND_UP_TIME, 1.0)
	if not falling:
		return
	fall_speed += 2400.0 * delta
	fall_y += fall_speed * delta
	if fall_y < TABLE_Y - _radius():
		return
	falling = false
	squish = 1.0
	match piece.throw_down(wind_up, (throw_x - CENTER_X) / WHEEL_RADIUS):
		ClayPiece.ThrowResult.STUCK:
			_go_to(Step.SEAL)
		ClayPiece.ThrowResult.TOO_SOFT:
			throw_message = "It didn't stick. Hold longer and throw it down firmly."
		ClayPiece.ThrowResult.OFF_CENTER:
			throw_message = "Too far from the middle. Pick it up and try again."
	wind_up = 0.0


# --- Text and buttons ---

func _update_ui() -> void:
	title.text = TITLES[step]
	hint.text = _hint_text()
	readout.text = _readout_text()
	add_button.visible = step == Step.WEIGH
	remove_button.visible = step == Step.WEIGH
	water_button.visible = step == Step.SEAL
	water_button.disabled = piece.wet
	wheel_button.visible = step == Step.SEAL
	wheel_button.text = "Stop wheel" if wheel_on else "Start wheel"
	next_button.visible = (
		(step == Step.WEIGH and piece.is_weighed())
		or (step == Step.WEDGE and piece.is_wedged())
		or (step == Step.BALL and piece.is_ball()))


func _hint_text() -> String:
	match step:
		Step.WEIGH:
			return "Hold a button to add clay from the bag or take some off."
		Step.WEDGE:
			if piece.is_wedged():
				return "No more air bubbles."
			return "Press on the clay, drag down to push, then let go. Repeat until the bubbles are gone."
		Step.BALL:
			if piece.is_ball():
				return "Nice and round."
			return "Click around the clay to pat it. Aim for the bumps."
		Step.THROW:
			if throw_message != "":
				return throw_message
			return "Line it up over the middle. Hold to wind up, then let go to throw."
		Step.SEAL:
			if not piece.wet:
				return "Wet the clay first."
			if not wheel_on:
				return "Start the wheel."
			return "Hold your finger on the bottom edge for one full turn."
	return "Your clay is sealed to the wheel."


func _readout_text() -> String:
	match step:
		Step.WEIGH:
			return "%.1f lb\n%s" % [piece.weight, piece.size_name()]
		Step.SEAL:
			return "Sealed: %d%%" % floori(piece.seal * 100.0)
		Step.DONE:
			return "%.1f lb, %s" % [piece.weight, _landing_text()]
	return ""


func _landing_text() -> String:
	return "landed close to the middle" if absf(piece.offset) < 0.08 else "landed a little off-center"


# --- Positions ---

func _radius() -> float:
	return ONE_POUND_RADIUS * pow(maxf(piece.weight, 0.0), 1.0 / 3.0)


func _clay_center() -> Vector2:
	return Vector2(CENTER_X, TABLE_Y - _radius())


func _touching_clay() -> bool:
	return mouse.distance_to(_clay_center()) < _radius() * 1.35


func _touching_base() -> bool:
	return absf(mouse.y - TABLE_Y) < 60.0 and absf(mouse.x - CENTER_X) < _radius() + 90.0


func _held_x() -> float:
	return clampf(mouse.x, CENTER_X - 420.0, CENTER_X + 420.0)


func _held_y() -> float:
	return 470.0 - 130.0 * wind_up


# --- Drawing (all placeholder) ---

func _draw() -> void:
	draw_rect(Rect2(0, 0, 1920, 1080), Color("ecdec7"))
	if step >= Step.THROW:
		_draw_wheel()
	else:
		draw_rect(Rect2(0, TABLE_Y, 1920, 280), TABLE_COLOR)

	match step:
		Step.WEIGH:
			_draw_bag()
			_draw_scale()
			if piece.weight > 0.02:
				_draw_lump(Vector2(CENTER_X, TABLE_Y - 90.0 - _radius()), Vector2.ONE)
		Step.WEDGE:
			_draw_wedging()
		Step.BALL:
			_draw_lump(_clay_center(), Vector2(1.0 - 0.06 * squish, 1.0 + 0.03 * squish))
			_draw_patting_hands()
		Step.THROW:
			var spot := Vector2(throw_x, fall_y) if falling else Vector2(_held_x(), _held_y())
			_draw_lump(spot, Vector2.ONE)
		Step.SEAL, Step.DONE:
			_draw_clay_on_wheel()


func _draw_bag() -> void:
	var bag := PackedVector2Array([
		Vector2(250, 800), Vector2(225, 560), Vector2(300, 440), Vector2(350, 415),
		Vector2(410, 415), Vector2(460, 440), Vector2(535, 560), Vector2(510, 800)])
	draw_colored_polygon(bag, Color("d8d5cc"))
	draw_rect(Rect2(275, 580, 210, 200), CLAY_COLOR.lerp(Color("d8d5cc"), 0.35))
	draw_line(Vector2(340, 440), Vector2(420, 440), DARK_COLOR, 12.0)


func _draw_scale() -> void:
	draw_rect(Rect2(CENTER_X - 150, TABLE_Y - 70, 300, 70), METAL_COLOR)
	draw_rect(Rect2(CENTER_X - 210, TABLE_Y - 90, 420, 22), METAL_COLOR.lightened(0.3))


func _draw_lump(center: Vector2, stretch: Vector2) -> void:
	var r := _radius()
	var points := PackedVector2Array()
	for i in piece.outline.size():
		var angle := TAU * i / piece.outline.size()
		points.append(center + Vector2.from_angle(angle) * piece.outline[i] * r * stretch)
	draw_colored_polygon(points, CLAY_COLOR)
	points.append(points[0])
	draw_polyline(points, DARK_COLOR, 5.0, true)


func _draw_wedging() -> void:
	var r := _radius()
	var stretch := Vector2(1.0 + 0.35 * push, 1.0 - 0.35 * push)
	var center := Vector2(CENTER_X, TABLE_Y - r * stretch.y)
	_draw_lump(center, stretch)
	# Each push rolls the clay and leaves fewer bubbles.
	for i in ceili(piece.air_left() * 12.0):
		var distance := r * (0.25 + 0.5 * fmod(i * 0.37, 1.0))
		draw_circle(center + Vector2.from_angle(i * 2.4 + roll) * distance * stretch, 7.0, PALE_COLOR)
	if holding:
		var top := center.y - r * stretch.y
		draw_circle(Vector2(CENTER_X - 45, top + 10), 42.0, HAND_COLOR)
		draw_circle(Vector2(CENTER_X + 45, top + 10), 42.0, HAND_COLOR)


func _draw_patting_hands() -> void:
	if not _touching_clay() or piece.is_ball():
		return
	var direction := (mouse - _clay_center()).normalized()
	var distance := _radius() + 45.0 - 25.0 * squish
	draw_circle(_clay_center() + direction * distance, 45.0, HAND_COLOR)
	draw_circle(_clay_center() - direction * distance, 45.0, HAND_COLOR)


func _draw_wheel() -> void:
	draw_rect(Rect2(0, 960, 1920, 120), TABLE_COLOR)
	draw_rect(Rect2(CENTER_X - 45, TABLE_Y + 30, 90, 130), METAL_COLOR.darkened(0.25))
	draw_rect(Rect2(CENTER_X - WHEEL_RADIUS, TABLE_Y, WHEEL_RADIUS * 2.0, 34), METAL_COLOR)
	# Marks on the rim show the wheel turning.
	for i in 4:
		var angle := spin + TAU * i / 4.0
		if sin(angle) > 0.0:
			draw_rect(Rect2(CENTER_X + cos(angle) * (WHEEL_RADIUS - 8.0) - 6.0, TABLE_Y + 8, 12, 18), DARK_COLOR)
	if step == Step.THROW:
		draw_rect(Rect2(CENTER_X - 7, TABLE_Y - 26, 14, 26), DARK_COLOR)


func _draw_clay_on_wheel() -> void:
	var r := _radius()
	# Off-center clay swings from side to side as the wheel turns.
	var center := Vector2(
		CENTER_X + piece.offset * WHEEL_RADIUS * cos(spin),
		TABLE_Y - r * (0.75 - 0.12 * squish))
	var points := PackedVector2Array()
	for i in 65:
		var point := center + Vector2.from_angle(TAU * i / 64.0) * r * Vector2(1.05 + 0.1 * squish, 1.0)
		points.append(Vector2(point.x, minf(point.y, TABLE_Y)))
	_draw_dome(points)

	for i in 5:
		var angle := spin + TAU * i / 5.0
		if sin(angle) > 0.0:
			var height := -0.35 + 0.22 * i
			var width := sqrt(1.0 - height * height) * 0.95
			draw_circle(center + Vector2(cos(angle) * width, height) * r, 5.0, DARK_COLOR)

	var base := r * 0.72
	draw_line(Vector2(center.x - base, TABLE_Y - 3), Vector2(center.x + base, TABLE_Y - 3), DARK_COLOR, 6.0)
	if piece.seal > 0.0:
		draw_line(
			Vector2(center.x - base, TABLE_Y - 4),
			Vector2(center.x - base + 2.0 * base * piece.seal, TABLE_Y - 4), WET_CLAY_COLOR, 16.0)
	if step == Step.SEAL and piece.wet and wheel_on:
		draw_circle(mouse, 26.0, HAND_COLOR if not _touching_base() else Color(HAND_COLOR, 0.9))


func _draw_dome(points: PackedVector2Array) -> void:
	# Points flattened against the wheel repeat, so keep only its two corners.
	var dome := PackedVector2Array()
	for i in points.size() - 1:
		var on_wheel := points[i].y >= TABLE_Y
		var inside := on_wheel and points[i - 1].y >= TABLE_Y and points[i + 1].y >= TABLE_Y
		if not inside:
			dome.append(points[i])
	draw_colored_polygon(dome, WET_CLAY_COLOR if piece.wet else CLAY_COLOR)
	dome.append(dome[0])
	draw_polyline(dome, DARK_COLOR, 5.0, true)
