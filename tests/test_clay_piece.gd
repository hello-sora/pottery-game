extends SceneTree
## Run with: godot --headless --path . --script res://tests/test_clay_piece.gd

const ClayPiece = preload("res://systems/pottery/clay_piece.gd")

var failures := 0


func _init() -> void:
	var sizes := {0.2: "Not", 1.0: "Small", 2.0: "Medium", 3.0: "Medium", 4.0: "Between", 5.0: "Large"}
	for pounds: float in sizes:
		var sized := ClayPiece.new(1)
		sized.add_weight(pounds)
		check(sized.size_name().begins_with(sizes[pounds]), "%s lb size name" % pounds)

	for shape_seed in 200:
		var lump := ClayPiece.new(shape_seed)
		check(not lump.is_ball(), "clay starts lumpy")
		var pats := 0
		while not lump.is_ball() and pats < 50:
			lump.pat(pats * 0.8)
			pats += 1
		check(pats >= 3 and pats <= 16, "ball takes a few pats, took %d" % pats)

	for pounds: float in [1.0, 8.0]:
		var counts := {}
		for shape_seed in 200:
			var lump := ClayPiece.new(shape_seed)
			lump.add_weight(pounds)
			counts[lump.pushes_needed()] = true
		var expected := range(3 + int(pounds), 8 + int(pounds))
		var seen := counts.keys()
		seen.sort()
		check(seen == expected, "%s lb pushes vary, saw %s" % [pounds, seen])

	var piece := ClayPiece.new(1)
	piece.add_weight(1.0)
	for i in piece.pushes_needed():
		check(not piece.is_wedged(), "still has air")
		piece.wedge_push()
	check(piece.is_wedged() and is_zero_approx(piece.air_left()), "wedging removes all air")

	check(piece.throw_down(0.2, 0.0) == ClayPiece.ThrowResult.TOO_SOFT, "soft throw doesn't stick")
	check(piece.throw_down(1.0, 0.8) == ClayPiece.ThrowResult.OFF_CENTER, "wide throw misses")
	check(not piece.stuck, "failed throws can be retried")
	check(piece.throw_down(1.0, 0.1) == ClayPiece.ThrowResult.STUCK, "firm throw sticks")

	piece.press_seal(1.0)
	check(not piece.is_sealed(), "dry clay doesn't seal")
	piece.wet = true
	piece.press_seal(1.0)
	check(piece.is_sealed(), "wet clay seals in one turn")

	print("All tests passed" if failures == 0 else "%d checks failed" % failures)
	quit(mini(failures, 1))


func check(passed: bool, what: String) -> void:
	if not passed:
		failures += 1
		printerr("FAILED: ", what)
