class_name EnemyHealthBar
extends RefCounted
## Small health bar drawn over an enemy instead of a HP number. Enemies only
## show it once they have lost HP. It is drawn by the enemy's own _draw(), so it
## is hidden together with the enemy under fog of war.

const HEIGHT_PX: float = 4.0
const BORDER_PX: float = 1.0
const BACKGROUND_COLOR := Color("#2b1d1f")
const FULL_COLOR := Color("#a3be8c")
const LOW_COLOR := Color("#bf616a")


## Width in pixels of the filled part: empty only at 0 HP, otherwise at least one
## pixel so an almost-dead enemy still shows a sliver.
static func fill_width(ratio: float, bar_width: float) -> float:
	if ratio <= 0.0:
		return 0.0
	return maxf(roundf(bar_width * minf(ratio, 1.0)), 1.0)


## Green when healthy, shading to red as the enemy nears death.
static func fill_color(ratio: float) -> Color:
	return LOW_COLOR.lerp(FULL_COLOR, clampf(ratio, 0.0, 1.0))


## Draws the bar on [param canvas] with its bottom edge centred on [param bottom_center].
static func draw(canvas: CanvasItem, bottom_center: Vector2, ratio: float, bar_width: float) -> void:
	var top_left := bottom_center - Vector2(bar_width * 0.5, HEIGHT_PX)
	var border := Vector2.ONE * BORDER_PX
	canvas.draw_rect(
		Rect2(top_left - border, Vector2(bar_width, HEIGHT_PX) + border * 2.0),
		BACKGROUND_COLOR
	)
	var filled := fill_width(ratio, bar_width)
	if filled > 0.0:
		canvas.draw_rect(Rect2(top_left, Vector2(filled, HEIGHT_PX)), fill_color(ratio))
