extends RefCounted
## One piece of clay and the rules for preparing it. No drawing or input here.

const MIN_WEIGHT := 0.5
const MAX_WEIGHT := 8.0

## Wedging takes this many pushes, plus about one per pound, plus a random extra.
const BASE_PUSHES := 3
const MAX_EXTRA_PUSHES := 4

## How many points make up the clay's outline.
const OUTLINE_POINTS := 64
## How bumpy the clay may be and still count as a ball (0 = perfect circle).
const ROUND_ENOUGH := 0.05
## How much of the outline one pat affects, in radians either side of the hand.
const PAT_WIDTH := 0.9
## How much one pat smooths (0 = nothing, 1 = instantly round).
const PAT_STRENGTH := 0.6

## The clay must be thrown at least this hard to stick (0 to 1).
const MIN_THROW_POWER := 0.5
## How far from the wheel's middle the clay may land (1 = the wheel's edge).
const MAX_OFFSET := 0.35
## Turns of the wheel needed to seal the bottom edge.
const SEAL_TURNS := 1.0

enum ThrowResult { STUCK, TOO_SOFT, OFF_CENTER }

var weight := 0.0
var pushes := 0
var extra_pushes := 0
var outline := PackedFloat32Array()
var stuck := false
## Where the clay landed: 0 is the wheel's middle, -1 and 1 are its edges.
var offset := 0.0
var wet := false
var seal := 0.0


func _init(shape_seed: int = randi()) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = shape_seed
	extra_pushes = rng.randi_range(0, MAX_EXTRA_PUSHES)
	var a := rng.randf_range(0.0, TAU)
	var b := rng.randf_range(0.0, TAU)
	for i in OUTLINE_POINTS:
		var angle := TAU * i / OUTLINE_POINTS
		outline.append(1.0 + 0.14 * sin(2.0 * angle + a) + 0.08 * sin(5.0 * angle + b))


func add_weight(pounds: float) -> void:
	weight = clampf(weight + pounds, 0.0, MAX_WEIGHT)


## Rounds to what the scale shows, so the piece weighs what the player saw.
func settle_weight() -> void:
	weight = snappedf(weight, 0.1)


func is_weighed() -> bool:
	return weight >= MIN_WEIGHT


func size_name() -> String:
	var shown := snappedf(weight, 0.1)
	if shown < MIN_WEIGHT:
		return "Not enough clay yet"
	if shown <= 1.0:
		return "Small: cups"
	if shown <= 3.0:
		return "Medium: bowls"
	if shown < 5.0:
		return "Between medium and large"
	return "Large: big or multi-part pieces"


## Bigger pieces take more wedging, and every piece is a little different.
func pushes_needed() -> int:
	return BASE_PUSHES + roundi(weight) + extra_pushes


func wedge_push() -> void:
	pushes = mini(pushes + 1, pushes_needed())


## Air left in the clay, from 1 (none removed) to 0 (all removed).
func air_left() -> float:
	return 1.0 - float(pushes) / pushes_needed()


func is_wedged() -> bool:
	return pushes >= pushes_needed()


## Pats with cupped hands: one at this angle, the other directly opposite.
func pat(angle: float) -> void:
	for i in OUTLINE_POINTS:
		var point_angle := TAU * i / OUTLINE_POINTS
		var distance := minf(
			absf(angle_difference(angle, point_angle)),
			absf(angle_difference(angle + PI, point_angle)))
		if distance < PAT_WIDTH:
			var strength := PAT_STRENGTH * (0.5 + 0.5 * cos(PI * distance / PAT_WIDTH))
			outline[i] = lerpf(outline[i], 1.0, strength)


func bumpiness() -> float:
	var worst := 0.0
	for r in outline:
		worst = maxf(worst, absf(r - 1.0))
	return worst


func is_ball() -> bool:
	return bumpiness() <= ROUND_ENOUGH


func throw_down(power: float, landing_offset: float) -> ThrowResult:
	if absf(landing_offset) > MAX_OFFSET:
		return ThrowResult.OFF_CENTER
	if power < MIN_THROW_POWER:
		return ThrowResult.TOO_SOFT
	stuck = true
	offset = landing_offset
	return ThrowResult.STUCK


## Presses a finger around the bottom edge while the wheel turns.
func press_seal(turns: float) -> void:
	if stuck and wet:
		seal = minf(seal + turns / SEAL_TURNS, 1.0)


func is_sealed() -> bool:
	return seal >= 1.0
