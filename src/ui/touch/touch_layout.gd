class_name TouchLayout
extends RefCounted
## Pure layout of the on-screen touch buttons, in viewport units (the 384x216 frame).
## Movement sits bottom-left, Run and Jump bottom-right (mirrored when left-handed) and
## Pause top-right. Everything stays inside the safe rect (notches, rounded corners).
## Hit areas are larger than the drawn buttons and reach the nearest screen edges, so a
## thumb that lands a little off (or in the corner) still counts.

const LEFT: StringName = &"left"
const RIGHT: StringName = &"right"
const RUN: StringName = &"run"
const JUMP: StringName = &"jump"
const PAUSE: StringName = &"pause"
## Bottom-row buttons, in draw order.
const PAD_IDS: Array[StringName] = [LEFT, RIGHT, RUN, JUMP]

## Drawn button size per size index (S / M / L). Matches the generated sprites.
const BUTTON_SIZES: Array[int] = [24, 30, 38]
const PAUSE_SIZES: Array[int] = [18, 20, 24]
## Space between the button clusters and the safe rect edge.
const MARGIN: int = 6
const GAP: int = 6
## Extra hit area around every drawn button. With M buttons (30 + 2 * 8 = 46 units) the hit
## area is well above the ~44 pt touch-target guideline on a phone in landscape.
const HIT_PAD: int = 8
## Movement buttons also accept touches this far above them (thumbs drift upward).
const PAD_EXTRA_TOP: int = 10


## Size index (0 = S, 1 = M, 2 = L) nearest to a Settings.touch_size multiplier.
static func size_index(multiplier: float) -> int:
	var best := 0
	for i: int in Settings.TOUCH_SIZES.size():
		if (
			absf(Settings.TOUCH_SIZES[i] - multiplier)
			< absf(Settings.TOUCH_SIZES[best] - multiplier)
		):
			best = i
	return best


## Drawn rects for every button id. safe is the usable area (usually the whole view).
static func visual_rects(
	view_size: Vector2, safe: Rect2, size_idx: int, left_handed: bool
) -> Dictionary[StringName, Rect2]:
	var idx := clampi(size_idx, 0, BUTTON_SIZES.size() - 1)
	var b := float(BUTTON_SIZES[idx])
	var p := float(PAUSE_SIZES[idx])
	var area := safe.intersection(Rect2(Vector2.ZERO, view_size))
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		area = Rect2(Vector2.ZERO, view_size)
	var left_x := area.position.x + MARGIN
	var right_x := area.end.x - MARGIN
	var bottom := area.end.y - MARGIN
	var raise := roundf(b / 3.0)
	var rects: Dictionary[StringName, Rect2] = {
		LEFT: Rect2(left_x, bottom - b, b, b),
		RIGHT: Rect2(left_x + b + GAP, bottom - b, b, b),
		RUN: Rect2(right_x - 2.0 * b - GAP, bottom - b, b, b),
		JUMP: Rect2(right_x - b, bottom - b - raise, b, b),
		PAUSE: Rect2(right_x - p, area.position.y + 4.0, p, p),
	}
	if left_handed:
		for id: StringName in PAD_IDS:
			var rect := rects[id]
			rect.position.x = area.position.x + area.end.x - rect.end.x
			rects[id] = rect
		# Mirror the clusters, but keep Left on the left of Right.
		var left_rect := rects[LEFT]
		rects[LEFT] = rects[RIGHT]
		rects[RIGHT] = left_rect
	for id: StringName in rects:
		var rect := rects[id]
		rects[id] = Rect2(rect.position.round(), rect.size)
	return rects


## Hit rect for a drawn rect: padded, and stretched to any screen edge it is close to.
static func hit_rect(id: StringName, visual: Rect2, view_size: Vector2) -> Rect2:
	var hit := visual.grow(HIT_PAD)
	if id in [LEFT, RIGHT]:
		hit = hit.grow_side(SIDE_TOP, PAD_EXTRA_TOP)
	var reach := float(HIT_PAD + MARGIN) * 2.0
	if hit.position.x <= reach:
		hit = hit.expand(Vector2(0.0, hit.position.y))
	if view_size.x - hit.end.x <= reach:
		hit = hit.expand(Vector2(view_size.x, hit.position.y))
	if hit.position.y <= reach:
		hit = hit.expand(Vector2(hit.position.x, 0.0))
	if view_size.y - hit.end.y <= reach:
		hit = hit.expand(Vector2(hit.position.x, view_size.y))
	return hit.intersection(Rect2(Vector2.ZERO, view_size))


## Usable rect in viewport units from safe-area insets given in window pixels (left, top,
## right, bottom). The letterbox bars already keep the game away from a notch, so only the
## part of an inset that reaches into the scaled frame counts.
static func safe_rect(
	view_size: Vector2, window_size: Vector2, insets_px: Vector4, integer_scale: bool
) -> Rect2:
	var full := Rect2(Vector2.ZERO, view_size)
	if view_size.x <= 0.0 or view_size.y <= 0.0 or window_size.x <= 0.0 or window_size.y <= 0.0:
		return full
	var scale := minf(window_size.x / view_size.x, window_size.y / view_size.y)
	if integer_scale and scale >= 1.0:
		scale = floorf(scale)
	var bar := (window_size - view_size * scale) * 0.5
	var left := maxf(0.0, insets_px.x - bar.x) / scale
	var top := maxf(0.0, insets_px.y - bar.y) / scale
	var right := maxf(0.0, insets_px.z - bar.x) / scale
	var bottom := maxf(0.0, insets_px.w - bar.y) / scale
	return Rect2(
		Vector2(ceilf(left), ceilf(top)),
		view_size - Vector2(ceilf(left) + ceilf(right), ceilf(top) + ceilf(bottom))
	)
