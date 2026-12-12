extends CanvasLayer
class_name GameUI
## 全部 UI  programmatic 构建：选人、HUD、行动栏、香、日志、终局。

signal setup_done(schools: Array, breach: int)
signal action_requested(kind: String)
signal end_turn_requested
signal restart_requested
signal disciple_selected(id: int)
signal cancel_requested


var _select_root: Control
var _hud: Control
var _res_label: Label
var _round_label: Label
var _breach_label: Label
var _incense: IncenseStick
var _cards := {}       # disciple.id -> PanelContainer
var _ap_labels := {}
var _qi_labels := {}
var _action_box: VBoxContainer
var _pending_label: Label
var _log: RichTextLabel
var _end_overlay: Control
var _picked: Array = []
var _difficulty: OptionButton
var _school_cards := {}

func _ready() -> void:
	layer = 10

# ------------------------------------------------------------ 选人画面

func show_select_screen() -> void:
	_select_root = Control.new()
	_select_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_select_root)
	var bg := ColorRect.new()
	bg.color = Color("14110e")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_select_root.add_child(bg)

	var box := VBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = -430
	box.offset_right = 430
	box.offset_top = -320
	box.offset_bottom = 380
	box.add_theme_constant_override("separation", 18)
	_select_root.add_child(box)

	var title := Label.new()
	title.text = "一 炷 香"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Art.PAPER)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := Label.new()
	sub.text = "道教镇鬼 · 回合制策略　——　十二炷香烧完之前，把这座镇上的鬼都送走"
	sub.add_theme_color_override("font_color", Art.ZHE)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	var hint := Label.new()
	hint.text = "择三派弟子（没有任何队伍能解所有问题）："
	hint.add_theme_color_override("font_color", Art.PAPER)
	box.add_child(hint)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	for s in Defs.SCHOOL_NAME.keys():
		var card := PanelContainer.new()
		var vb := VBoxContainer.new()
		vb.custom_minimum_size = Vector2(270, 96)
		var nm := Label.new()
		nm.text = Defs.SCHOOL_NAME[s]
		nm.add_theme_font_size_override("font_size", 26)
		nm.add_theme_color_override("font_color", Art.SCHOOL_SASH[s])
		vb.add_child(nm)
		var ds := Label.new()
		ds.text = Defs.SCHOOL_DESC[s]
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ds.add_theme_color_override("font_color", Color("9a8f7c"))
		vb.add_child(ds)
		card.add_child(vb)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("1b1815")
		sb.set_border_width_all(2)
		sb.border_color = Color("3a352c")
		sb.set_corner_radius_all(6)
		card.add_theme_stylebox_override("panel", sb)
		card.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_toggle_school(s, card, sb))
		grid.add_child(card)
		_school_cards[s] = [card, sb]

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 10)
	var dl := Label.new()
	dl.text = "失守时限（鬼占庙格后还可支撑几炷香）："
	dl.add_theme_color_override("font_color", Art.PAPER)
	diff_row.add_child(dl)
	_difficulty = OptionButton.new()
	_difficulty.add_item("0 · 踩上即败（最难）", 0)
	_difficulty.add_item("1 · 一炷香", 1)
	_difficulty.add_item("2 · 两炷香", 2)
	_difficulty.selected = 2  # 12 格地图压力更大，默认两炷香
	diff_row.add_child(_difficulty)
	box.add_child(diff_row)

	_start_btn = Button.new()
	_start_btn.text = "起 局"
	_start_btn.add_theme_font_size_override("font_size", 30)
	_start_btn.custom_minimum_size = Vector2(0, 64)
	_start_btn.disabled = true
	_start_btn.pressed.connect(func():
		setup_done.emit(_picked.duplicate(), _difficulty.get_selected_id()))
	box.add_child(_start_btn)

var _start_btn: Button

func _toggle_school(s: int, card: PanelContainer, sb: StyleBoxFlat) -> void:
	if _picked.has(s):
		_picked.erase(s)
		sb.border_color = Color("3a352c")
	elif _picked.size() < 3:
		_picked.append(s)
		sb.border_color = Art.ZHU
	_start_btn.disabled = _picked.size() != 3

func hide_select_screen() -> void:
	if _select_root:
		_select_root.queue_free()
		_select_root = null
	_build_hud()

# ------------------------------------------------------------ HUD

func _build_hud() -> void:
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE  # 空白处点击要穿透到棋盘点选
	add_child(_hud)

	_res_label = _mk_label(_hud, Vector2(20, 12), "")
	_round_label = _center_top_label(_hud, 12)
	_round_label.add_theme_font_size_override("font_size", 22)
	_breach_label = _center_top_label(_hud, 46)
	_breach_label.add_theme_color_override("font_color", Art.ZHU)
	_breach_label.add_theme_font_size_override("font_size", 20)

	var legend := _mk_label(_hud, Vector2(0, 12), "青灰·鬼→超度　墨绿·精怪→封印　纸白·尸→断根")
	legend.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	legend.position = Vector2(-560, 12)
	legend.size = Vector2(540, 30)
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	legend.add_theme_color_override("font_color", Color("9a8f7c"))

	_incense = IncenseStick.new()
	_incense.position = Vector2(36, 620)
	_incense.size = Vector2(80, 380)
	_hud.add_child(_incense)

	_pending_label = _mk_label(_hud, Vector2(0, 0), "")
	_pending_label.anchor_left = 1.0
	_pending_label.anchor_right = 1.0
	_pending_label.offset_left = -320
	_pending_label.offset_right = -10
	_pending_label.anchor_top = 1.0
	_pending_label.anchor_bottom = 1.0
	_pending_label.offset_top = -262
	_pending_label.offset_bottom = -202
	_pending_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pending_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pending_label.add_theme_color_override("font_color", Art.ZHE)

	var right := VBoxContainer.new()
	right.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	right.position = Vector2(-320, -200)
	right.set_deferred("size", Vector2(310, 190))  # 锚点已定，size 延迟设避免被覆盖
	right.add_theme_constant_override("separation", 5)
	_hud.add_child(right)
	_action_box = VBoxContainer.new()
	_action_box.add_theme_constant_override("separation", 4)
	right.add_child(_action_box)
	var end_btn := Button.new()
	end_btn.text = "结束回合（空格）"
	end_btn.pressed.connect(func(): end_turn_requested.emit())
	right.add_child(end_btn)

	_log = RichTextLabel.new()
	# 右上角一个 540×380 的日志框（显式锚点，别用 RIGHT_WIDE：那是通高的）
	_log.anchor_left = 1.0
	_log.anchor_right = 1.0
	_log.offset_left = -560
	_log.offset_right = -20
	_log.offset_top = 90
	_log.offset_bottom = 470
	_log.mouse_filter = Control.MOUSE_FILTER_PASS  # 不挡下面的点击
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.add_theme_color_override("default_color", Color("c2b8a5"))
	_hud.add_child(_log)

func _center_top_label(parent: Control, y: float) -> Label:
	var l := Label.new()
	l.anchor_left = 0.5
	l.anchor_right = 0.5
	l.offset_left = -280
	l.offset_right = 280
	l.offset_top = y
	l.offset_bottom = y + 30
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", Art.PAPER)
	parent.add_child(l)
	return l

func _mk_label(parent: Control, pos: Vector2, text: String) -> Label:
	var l := Label.new()
	l.position = pos
	l.text = text
	l.add_theme_color_override("font_color", Art.PAPER)
	parent.add_child(l)
	return l

func set_pending(text: String) -> void:
	if _pending_label:
		_pending_label.text = text

func log(text: String) -> void:
	if _log:
		_log.append_text(text + "\n")

# ------------------------------------------------------------ 刷新

func refresh(state: GameState, selected_id: int) -> void:
	if _hud == null:
		return
	_res_label.text = "符 ×%d　桃木钉 ×%d　火油 ×%d" % [state.talismans, state.nails, state.fire]
	_round_label.text = "第 %d / %d 炷香" % [state.round, GameState.INCENSE_TOTAL]
	if state.breach_cd >= 0:
		_breach_label.text = "⚠ 城隍庙告急：还剩 %d 炷香驱鬼" % state.breach_cd
	else:
		_breach_label.text = ""
	set_incense(state)
	_refresh_cards(state, selected_id)
	_refresh_actions(state, selected_id)

func set_incense(state: GameState) -> void:
	if _incense:
		_incense.fraction = float(state.incense_left) / GameState.INCENSE_TOTAL
		_incense.queue_redraw()

func _refresh_cards(state: GameState, selected_id: int) -> void:
	# 首次或重开时重建
	if _cards.size() != state.disciples.size():
		for c in _cards.values():
			c.queue_free()
		_cards.clear()
		_ap_labels.clear()
		_qi_labels.clear()
		var row := HBoxContainer.new()
		row.anchor_left = 0.06
		row.anchor_right = 0.66
		row.anchor_top = 1.0
		row.anchor_bottom = 1.0
		row.offset_top = -150
		row.offset_bottom = -14
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		row.name = "CardsRow"
		_hud.add_child(row)
		for d in state.disciples:
			var card := PanelContainer.new()
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color("1b1815", 0.92)
			sb.set_border_width_all(2)
			sb.border_color = Color("3a352c")
			sb.set_corner_radius_all(6)
			card.add_theme_stylebox_override("panel", sb)
			card.custom_minimum_size = Vector2(210, 130)
			var vb := VBoxContainer.new()
			var nm := Label.new()
			nm.text = "%s弟子" % d.name()
			nm.add_theme_font_size_override("font_size", 22)
			nm.add_theme_color_override("font_color", Art.SCHOOL_SASH[d.school])
			vb.add_child(nm)
			var sash := ColorRect.new()
			sash.color = Art.SCHOOL_SASH[d.school]
			sash.custom_minimum_size = Vector2(0, 5)
			vb.add_child(sash)
			var ap := Label.new()
			vb.add_child(ap)
			var qi := Label.new()
			vb.add_child(qi)
			card.add_child(vb)
			var did := d.id
			card.gui_input.connect(func(ev: InputEvent):
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
					disciple_selected.emit(did))
			row.add_child(card)
			_cards[did] = card
			_ap_labels[did] = ap
			_qi_labels[did] = qi
			card.set_meta("sb", sb)
	for d in state.disciples:
		_ap_labels[d.id].text = "行动 " + "●".repeat(d.ap) + "○".repeat(Disciple.AP_PER_TURN - d.ap)
		_qi_labels[d.id].text = "气　 " + "▮".repeat(d.qi) + "▯".repeat(Disciple.QI_MAX - d.qi)
		var sb: StyleBoxFlat = _cards[d.id].get_meta("sb")
		sb.border_color = Art.ZHE if d.id == selected_id else Color("3a352c")

func _refresh_actions(state: GameState, selected_id: int) -> void:
	for c in _action_box.get_children():
		c.queue_free()
	var d := state.disciple_by_id(selected_id)
	if d == null:
		return
	var defs: Array = [["move", "移动"]]
	match d.school:
		Defs.School.FULU:
			defs.append_array([["zhenya", "镇压（1符）"], ["fengyin", "封印（2符）"]])
		Defs.School.LEIFA:
			defs.append(["wulei", "五雷（3气）"])
		Defs.School.NEIDAN:
			defs.append(["xingqi", "行气"])
		Defs.School.ZHAIJIAO:
			defs.append(["chaodu", "超度（2气·2行动）"])
		Defs.School.KANYU:
			defs.append_array([["kanyin", "阵封（2气）"], ["buzhen", "布阵（2气）"]])
		Defs.School.ZHUYOU:
			defs.append(["anhun", "安魂（1气）"])
	if state.nails + state.fire > 0:
		defs.append(["duangen", "断根（桃木钉/火油）"])
	for pair in defs:
		var b := Button.new()
		b.text = pair[1]
		b.disabled = d.ap <= 0
		var kind: String = pair[0]
		b.pressed.connect(func(): action_requested.emit(kind))
		_action_box.add_child(b)

# ------------------------------------------------------------ 终局

func show_end(won: bool, detail: String) -> void:
	_end_overlay = Control.new()
	_end_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_end_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(500, 0)
	box.add_theme_constant_override("separation", 20)
	_end_overlay.add_child(box)
	var t := Label.new()
	t.text = "天亮了" if won else "城隍庙失守"
	t.add_theme_font_size_override("font_size", 56)
	t.add_theme_color_override("font_color", Art.ZHE if won else Art.ZHU)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var d2 := Label.new()
	d2.text = detail
	d2.add_theme_color_override("font_color", Art.PAPER)
	d2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(d2)
	var b := Button.new()
	b.text = "再守一夜"
	b.custom_minimum_size = Vector2(0, 52)
	b.pressed.connect(func(): restart_requested.emit())
	box.add_child(b)
