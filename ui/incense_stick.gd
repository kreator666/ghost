extends Control
class_name IncenseStick
## 左下角那根真实的香：设定书要求玩家不看 UI 就知道还剩多久。
## 长度 = 剩余香数 / 12，顶端一点朱砂火，烧过的部分成灰。

var fraction := 1.0

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	var stick_h := h * 0.9
	var burn_h := stick_h * fraction
	# 香插
	draw_rect(Rect2(w * 0.2, h * 0.92, w * 0.6, h * 0.05), Color("3a2a24"))
	# 香体（灰 = 已烧，赭 = 未烧）
	draw_rect(Rect2(w * 0.5 - 3, h * 0.92 - stick_h + burn_h, 6, stick_h - burn_h), Color("6e675c"))
	draw_rect(Rect2(w * 0.5 - 3, h * 0.92 - stick_h, 6, burn_h), Color("c08a4e"))
	# 火头：朱砂一点，微微脉动
	var tip := Vector2(w * 0.5, h * 0.92 - stick_h)
	var pulse := 2.2 + 0.8 * sin(Time.get_ticks_msec() / 180.0)
	draw_circle(tip, pulse + 3.0, Color(0.70, 0.23, 0.18, 0.25))
	draw_circle(tip, pulse, Color("e2543e"))
	draw_circle(tip, 1.2, Color("f2ead4"))
	# 标签
	draw_string(ThemeDB.fallback_font, Vector2(0, h - 2), "%d/12" % roundi(fraction * 12), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("9a8f7c"))
