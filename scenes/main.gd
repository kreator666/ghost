extends Node3D
## 主编排器：持有 GameState，驱动回合循环。
## 逻辑与表现分离：Resolver 吐事件，这里只负责播和画。
## SMOKE=1 环境变量：自动开局、随机打两回合、截图、退出（供 CI 式自检）。

var state: GameState
var board: BoardView
var ui: GameUI
var camera: Camera3D

var ghost_views := {}    # ghost.id -> UnitView
var disciple_views := {} # disciple.id -> UnitView
var pending_mode := ""   # "" | "move" | 各 targeting 动作
var selected_disciple := -1
var busy := false        # 动画播放中锁输入
var selected_ring: Node3D  # 选中弟子脚下的金环

func _ready() -> void:
	_build_environment()
	board = BoardView.new()
	add_child(board)
	board.build(board)
	_build_camera()
	ui = GameUI.new()
	add_child(ui)
	ui.setup_done.connect(_on_setup_done)
	ui.action_requested.connect(_on_action_requested)
	ui.end_turn_requested.connect(_on_end_turn)
	ui.restart_requested.connect(_on_restart)
	ui.disciple_selected.connect(_select_disciple)
	ui.cancel_requested.connect(_cancel_mode)
	ui.show_select_screen()
	var smoke := OS.get_environment("SMOKE")
	if smoke == "1":
		_smoke_test()
	elif smoke == "2":
		_smoke_input_test()
	elif smoke == "3":
		_smoke_probe()
	elif smoke == "4":
		_smoke_censer_probe()

func _build_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("14110e")
	env.environment = e
	add_child(env)

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.rotation_degrees = Vector3(-30, 45, 0)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = 31.0
	add_child(camera)
	camera.position = camera.global_transform.basis.z * 55.0
	camera.position.y = maxf(camera.position.y, 30.0)
	camera.current = true

# ------------------------------------------------------------ 开局

func _on_setup_done(schools: Array, breach: int) -> void:
	state = GameState.new()
	state.new_game(schools, breach, randi())
	ghost_views.clear()
	disciple_views.clear()
	for d in state.disciples:
		var v := UnitView.new()
		v.as_disciple(d)
		v.position = _unit_pos(d.pos, d.id, false)
		add_child(v)
		disciple_views[d.id] = v
	selected_disciple = 0
	_make_selected_ring()
	ui.hide_select_screen()
	ui.refresh(state, selected_disciple)
	ui.log("第 1 炷香。鬼门将启，布防吧。")
	_run_round()

func _on_restart() -> void:
	get_tree().reload_current_scene()

# ------------------------------------------------------------ 回合循环

func _make_selected_ring() -> void:
	if selected_ring:
		selected_ring.queue_free()
	selected_ring = Node3D.new()
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4.2, 4.2)
	mi.mesh = plane
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = Art.tile_ring_texture(Art.ZHE, 128, 6.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	selected_ring.add_child(mi)
	add_child(selected_ring)
	selected_ring.visible = false

## 选中标识跟到弟子脚下
func _update_selected_ring() -> void:
	if selected_ring == null or state == null:
		return
	var d := state.disciple_by_id(selected_disciple)
	if d == null or state.over:
		selected_ring.visible = false
		return
	selected_ring.visible = true
	selected_ring.position = _unit_pos(d.pos, d.id, false) + Vector3(0, 0.05, 0)

func _run_round() -> void:
	if state.over:
		_finish()
		return
	_play_events(state.begin_round())
	_update_selected_ring()
	ui.refresh(state, selected_disciple)
	ui.log("—— 第 %d 炷香 ——" % state.round)

func _on_end_turn() -> void:
	if busy or state == null or state.over:
		return
	_cancel_mode()
	busy = true
	_play_events(state.end_round())
	_update_selected_ring()
	busy = false
	if state.over:
		_finish()
	else:
		_run_round()

func _finish() -> void:
	_cancel_mode()
	ui.refresh(state, selected_disciple)
	ui.show_end(state.won, "撑到了天亮" if state.won else state_lost_reason())

func state_lost_reason() -> String:
	return "城隍庙失守"

# ------------------------------------------------------------ 玩家行动

func _select_disciple(id: int) -> void:
	if state == null or state.over or busy:
		return
	selected_disciple = id
	_cancel_mode()
	_update_selected_ring()
	ui.refresh(state, selected_disciple)

func _cancel_mode() -> void:
	pending_mode = ""
	board.clear_all_highlights()
	ui.set_pending("")

func _on_action_requested(kind: String) -> void:
	if busy or state == null or state.over:
		return
	var d := state.disciple_by_id(selected_disciple)
	if d == null or d.ap <= 0:
		ui.log("这名弟子行动点用完了。")
		return
	if kind == "move":
		pending_mode = "move"
		ui.set_pending("移动：点选一个高亮格")
		for nb in Board.neighbors(d.pos):
			if state.units_at(nb) < Board.MAX_UNITS_PER_TILE:
				board.set_highlight(nb, Color("c08a4e"))
	elif kind == "buzhen":
		pending_mode = "buzhen"
		ui.set_pending("布阵：点选自身或相邻格")
		board.set_highlight(d.pos, Art.ZHU)
		for nb in Board.neighbors(d.pos):
			if not state.board.has_trap(nb):
				board.set_highlight(nb, Art.ZHU)
	elif kind == "xingqi":
		pending_mode = "xingqi"
		ui.set_pending("行气：点选一名相邻弟子")
		for o in state.disciples:
			if o.id != d.id and state.manhattan(d.pos, o.pos) <= 1:
				board.set_highlight(o.pos, Color("7fa06a"))
	elif kind == "duangen":
		_enter_target_mode(d, "duangen", Defs.Clan.SHI, "断根：点选一只尸（桃木钉×%d 火油×%d）" % [state.nails, state.fire])
	else:
		# 门派技：按门派映射目标族
		var clan := -1
		match kind:
			"chaodu", "anhun": clan = Defs.Clan.GUI
			"fengyin", "kanyin": clan = Defs.Clan.JING
			"wulei": clan = -2  # 镇压：对谁都可能（但多半要吃亏）
		_enter_target_mode(d, kind, clan, "%s：点选目标" % kind)

func _enter_target_mode(d: Disciple, kind: String, clan: int, hint: String) -> void:
	pending_mode = kind
	ui.set_pending(hint)
	for g in state.ghosts:
		if state.manhattan(d.pos, g.pos) > 1:
			continue
		if clan == -1:
			continue
		if clan == -2 or g.clan == clan:
			board.set_highlight(g.pos, Color("b23a2e"))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_cancel_mode()
		elif event.keycode == KEY_SPACE or event.keycode == KEY_ENTER:
			_on_end_turn()
		elif event.keycode >= KEY_1 and event.keycode <= KEY_3 and state != null:
			var ids: Array = state.disciples.map(func(d): return d.id)
			var idx: int = int(event.keycode) - KEY_1
			if idx < ids.size():
				_select_disciple(ids[idx])
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_click(event.position)

func _click(mouse: Vector2) -> void:
	if busy or state == null or state.over or pending_mode == "":
		return
	var d := state.disciple_by_id(selected_disciple)
	var hit := _pick(mouse)
	if pending_mode == "move" and hit.tile_ok:
		_try({"type": "move", "disciple": d.id, "to": hit.tile})
	elif pending_mode == "buzhen" and hit.tile_ok:
		_try({"type": "buzhen", "disciple": d.id, "to": hit.tile})
	elif pending_mode == "xingqi":
		for o in state.disciples:
			if o.pos == hit.tile and o.id != d.id:
				_try({"type": "xingqi", "disciple": d.id, "target": o.id})
				return
	elif hit.ghost_id != -1:
		_try({"type": pending_mode, "disciple": d.id, "target": hit.ghost_id})

func _try(action: Dictionary) -> void:
	var names := _snapshot_names()
	var events := Resolver.apply(state, action)
	var invalid := false
	for ev in events:
		if ev.type == "invalid":
			ui.log(ev.why)
			invalid = true
	if invalid:
		return
	_cancel_mode()
	_play_events(events, names)
	_sync_views()
	_update_selected_ring()
	ui.refresh(state, selected_disciple)

# ------------------------------------------------------------ 表现

const SLOT_OFFSETS := [Vector3(-1.4, 0, -0.4), Vector3(1.4, 0, -0.4), Vector3(-1.4, 0, 1.5), Vector3(1.4, 0, 1.5)]

## 单位落位：格子中心 + 槽位偏移（弟子先占槽，鬼随后），一格最多4个不重叠
func _unit_pos(p: Vector2i, unit_id: int = -1, is_ghost: bool = true) -> Vector3:
	if unit_id == -1:
		return BoardView.tile_origin(p)
	var idx := 0
	for d in state.disciples:
		if d.pos == p:
			if d.id == unit_id and not is_ghost:
				return _slot_pos(p, idx)
			idx += 1
	if is_ghost:
		var gi := 0
		for g in state.ghosts:
			if g.pos == p:
				if g.id == unit_id:
					return _slot_pos(p, idx + gi)
				gi += 1
	return BoardView.tile_origin(p)

func _slot_pos(p: Vector2i, slot: int) -> Vector3:
	var off: Vector3 = SLOT_OFFSETS[mini(slot, 3)]
	if p == Board.CENSER:
		off.z += 1.8  # 香炉广场占着格中后缘，站位推到前半场
	return BoardView.tile_origin(p) + off

func _play_events(events: Array, names: Dictionary = {}) -> void:
	for ev in events:
		match ev.type:
			"round":
				pass
			"spawn":
				var g := state.ghost_by_id(ev.id)
				if g == null:
					continue
				var v := UnitView.new()
				v.as_ghost(g)
				v.position = _unit_pos(ev.pos, ev.id, true)
				add_child(v)
				ghost_views[ev.id] = v
				v.bump_up(1.0)
				ui.log("起卦：%s（%s）现身%s" % [_gname(ev.id, names, ev), Defs.CLAN_NAME[ev.clan], "于牌坊外" if ev.get("gate", false) else ""])
			"ghost_move":
				pass  # 由 _sync_views 统一补间
			"upgrade":
				var gv: UnitView = ghost_views.get(ev.id)
				if gv:
					gv.as_ghost(state.ghost_by_id(ev.id))
					gv.flash(Art.ZHU)
				ui.log("%s 被镇压激怒，升了一级！" % _gname(ev.id, names))
			"levelup":
				var gv2: UnitView = ghost_views.get(ev.id)
				if gv2 and state.ghost_by_id(ev.id):
					gv2.as_ghost(state.ghost_by_id(ev.id))
				ui.log("三炷香尽，%s 乘势成了 %s" % [_gname(ev.id, names), state.ghost_by_id(ev.id).name()])
			"split":
				ui.log("%s 被镇压，裂成两只小祟！" % _gname(ev.id, names))
			"sealed":
				_remove_ghost_view(ev.id)
				ui.log("%s 被封印，收。" % _gname(ev.id, names))
			"redeemed":
				_remove_ghost_view(ev.id)
				board.set_decal(ev.at, "good")
				ui.log("%s 得%s，归于善灵，驻守此格。" % [_gname(ev.id, names), ev.how])
			"duangen":
				_remove_ghost_view(ev.id)
				ui.log("%s 断了地气（%s）。" % [_gname(ev.id, names), ev.used])
			"kill":
				_remove_ghost_view(ev.id)
				ui.log("%s 被雷火所灭。" % _gname(ev.id, names))
			"hurt":
				var gv3: UnitView = ghost_views.get(ev.id)
				var g3 := state.ghost_by_id(ev.id)
				if gv3 and g3:
					gv3.as_ghost(g3)
					gv3.flash(Color.WHITE)
			"no_effect":
				var gv4: UnitView = ghost_views.get(ev.id)
				if gv4:
					gv4.flash(Color("555555"))
				ui.log("无效——%s" % ev.why)
			"calm":
				ui.log("%s 安下了心，再安魂一次即可超度。" % _gname(ev.id, names))
			"trap":
				board.set_decal(ev.at, "trap")
				ui.log("阵法布成。")
			"trapped":
				var gv5: UnitView = ghost_views.get(ev.id)
				if gv5:
					gv5.flash(Art.INDIGO)
				ui.log("%s 踏入阵中，被困住了。" % _gname(ev.id, names))
			"incense":
				ui.set_incense(state)
			"village":
				ui.log("村民献上了符（+1）。")
			"village_fled":
				ui.log("民房被鬼所占，村民逃散……")
			"aura":
				pass
			"pond_slow":
				ui.log("%s 陷入水塘，被拖住了。" % _gname(ev.id, names))
			"qi":
				pass
			"breach":
				ui.log("城隍庙告急！还有 %d 炷香的时间驱鬼。" % ev.rounds_left)
			"move", "ghost_phase", "win", "lose":
				pass
	_sync_views()

func _sync_views() -> void:
	# 视图向逻辑状态对齐：消失的退场，移动/换皮的对齐
	var alive: Array = state.ghosts.map(func(g): return g.id)
	for id in ghost_views.keys():
		if not alive.has(id):
			_remove_ghost_view(id)
	for g in state.ghosts:
		var v: UnitView = ghost_views.get(g.id)
		if v == null:
			continue
		var target := _unit_pos(g.pos, g.id, true)
		if v.position.distance_to(target) > 0.05:
			v.hop_to(target)
		v.as_ghost(g)
		v.apply_depth()
	for d in state.disciples:
		var dv: UnitView = disciple_views.get(d.id)
		if dv:
			dv.position = _unit_pos(d.pos, d.id, false)
			dv.apply_depth()

func _remove_ghost_view(id: int) -> void:
	if ghost_views.has(id):
		ghost_views[id].dispose()
		ghost_views.erase(id)

func _snapshot_names() -> Dictionary:
	var names := {}
	for g in state.ghosts:
		names[g.id] = g.name()
	return names

func _ghost_name(id: int) -> String:
	var g := state.ghost_by_id(id)
	return g.name() if g else "那只鬼"

## 事件处理时鬼可能已被移除，优先用行动前的快照
func _gname(id: int, names: Dictionary, ev: Dictionary = {}) -> String:
	if names.has(id):
		return names[id]
	var g := state.ghost_by_id(id)
	if g:
		return g.name()
	if ev.has("clan") and ev.has("tier"):
		return Defs.FORMS[ev.clan][ev.tier][0]
	return "那只鬼"

# ------------------------------------------------------------ 拾取

func _pick(mouse: Vector2) -> Dictionary:
	var out := {"tile_ok": false, "tile": Vector2i(-1, -1), "ghost_id": -1}
	if camera == null:
		return out
	var from := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	if absf(dir.y) < 1e-5:
		return out
	var t := -from.y / dir.y
	if t < 0:
		return out
	var p := from + dir * t
	# tile_origin 以 (1.5,1.5) 为网格中心，这里必须严格用其逆变换
	var tile := Vector2i(roundi(p.x / BoardView.TILE + 1.5), roundi(p.z / BoardView.TILE + 1.5))
	if Board.in_bounds(tile):
		out.tile_ok = true
		out.tile = tile
	var best := 2.0
	for g in state.ghosts:
		if not Board.in_bounds(g.pos):
			continue
		var gp: Vector3 = _unit_pos(g.pos, g.id, true)
		var dxz := Vector2(p.x - gp.x, p.z - gp.z).length()
		if dxz < best:
			best = dxz
			out.ghost_id = g.id
	return out

# ------------------------------------------------------------ 冒烟自检

func _smoke_test() -> void:
	await get_tree().create_timer(0.4).timeout
	get_viewport().get_texture().get_image().save_png("user://smoke_select.png")
	_on_setup_done([Defs.School.FULU, Defs.School.ZHAIJIAO, Defs.School.KANYU], 1)
	await get_tree().create_timer(0.5).timeout
	# 随机打两回合
	for i in 2:
		if state.over:
			break
		_smoke_actions()
		_on_end_turn()
		await get_tree().create_timer(1.2).timeout
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png("user://smoke.png")
	print("SMOKE screenshot saved")
	get_tree().quit(0)

## SMOKE=3：隔离测试平面贴图渲染（环/光斑为什么不可见）
func _smoke_probe() -> void:
	await get_tree().create_timer(0.5).timeout
	ui.hide_select_screen()  # 否则全屏选人遮罩盖住 3D 场景
	await get_tree().process_frame
	# A: 环贴图 + 透明混合
	board.set_highlight(Vector2i(1, 1), Art.ZHE)
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png("user://smoke_probe.png")
	print("PROBE saved")
	get_tree().quit(0)

## SMOKE=4：两名弟子站上香炉格，验证不被铜炉遮挡
func _smoke_censer_probe() -> void:
	await get_tree().create_timer(0.4).timeout
	_on_setup_done([Defs.School.FULU, Defs.School.ZHAIJIAO, Defs.School.KANYU], 1)
	await get_tree().create_timer(0.4).timeout
	state.disciples[0].pos = Board.CENSER
	state.disciples[1].pos = Board.CENSER
	state.ghosts.append(Ghost.new(900, Defs.Clan.SHI, 0, Board.CENSER))
	_play_events([{"type": "spawn", "id": 900, "clan": Defs.Clan.SHI, "tier": 0, "pos": Board.CENSER, "gate": false}], {})
	_sync_views()
	ui.refresh(state, selected_disciple)
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png("user://smoke_censer.png")
	print("CENSER PROBE saved")
	get_tree().quit(0)

## SMOKE=2：注入真实鼠标事件走完整 UI 输入链路（选人→起局→行动→移动）
func _smoke_input_test() -> void:
	await get_tree().create_timer(0.6).timeout
	var ok := true
	# 1) 点三张门派卡
	var keys: Array = ui._school_cards.keys()
	for i in mini(3, keys.size()):
		var card: Control = ui._school_cards[keys[i]][0]
		await _inject_click(card.get_global_rect().get_center())
	if ui._picked.size() != 3:
		printerr("INPUT FAIL: 选人无效 _picked=", ui._picked)
		ok = false
	# 2) 点起局
	await _inject_click(ui._start_btn.get_global_rect().get_center())
	await get_tree().process_frame
	if state == null:
		printerr("INPUT FAIL: 起局后没有开局")
		ok = false
		return _input_test_done(ok)
	# 3) 点弟子卡选中，再点「移动」按钮
	await _inject_click(ui._cards[0].get_global_rect().get_center())
	await _inject_click(ui._action_box.get_child(0).get_global_rect().get_center())
	if pending_mode != "move":
		printerr("INPUT FAIL: 移动按钮未生效 pending=", pending_mode)
		ok = false
		return _input_test_done(ok)
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png("user://smoke_move.png")
	# 4) 点一个高亮邻格 → 弟子应移动（AP 减少）
	var d := state.disciples[0]
	var before_ap := d.ap
	var target := Vector2i(-1, -1)
	for nb in Board.neighbors(d.pos):
		if state.units_at(nb) < Board.MAX_UNITS_PER_TILE:
			target = nb
			break
	if target == Vector2i(-1, -1):
		return _input_test_done(ok)
	var world := BoardView.tile_origin(target)
	await _inject_click(camera.unproject_position(world + Vector3(0, 0, -1)))
	await get_tree().process_frame
	if d.ap >= before_ap:
		printerr("INPUT FAIL: 点击格子后弟子没有移动")
		ok = false
	_input_test_done(ok)

func _input_test_done(ok: bool) -> void:
	print("INPUT TEST ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)

func _inject_click(pos: Vector2) -> void:
	# 先送一个移动事件，让控件进入 hover 状态（贴近真实鼠标行为）
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	Input.parse_input_event(motion)
	await get_tree().process_frame
	for p in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = pos
		ev.pressed = p
		Input.parse_input_event(ev)
		await get_tree().process_frame

func _smoke_actions() -> void:
	var rng := RandomNumberGenerator.new()
	for d in state.disciples:
		var guard := 0
		while d.ap > 0 and guard < 4:
			guard += 1
			var acts: Array = []
			for g in state.ghosts:
				if state.manhattan(d.pos, g.pos) <= 1:
					acts.append({"type": ["fengyin", "chaodu", "duangen", "kanyin"].pick_random(), "disciple": d.id, "target": g.id})
			for nb in Board.neighbors(d.pos):
				if state.units_at(nb) < Board.MAX_UNITS_PER_TILE:
					acts.append({"type": "move", "disciple": d.id, "to": nb})
			if acts.is_empty():
				break
			var evs := Resolver.apply(state, acts.pick_random())
			var ok := true
			for ev in evs:
				if ev.type == "invalid":
					ok = false
			if ok:
				_play_events(evs, _snapshot_names.call())
