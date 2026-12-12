class_name GameState
## 整局游戏状态。纯数据 + 纯逻辑，不依赖场景树。
## 所有随机走内置 rng（可传种子），保证同一 action list 可回放。

const INCENSE_TOTAL := 12      # 一夜十二炷香
const START_TALISMANS := 12    # 符
const START_NAILS := 3         # 桃木钉
const START_FIRE := 3          # 火油

var board := Board.new()
var ghosts: Array[Ghost] = []
var disciples: Array[Disciple] = []
var talismans := START_TALISMANS
var nails := START_NAILS
var fire := START_FIRE

var incense_left := INCENSE_TOTAL
var round := 0                 # 当前是第几炷香（1 起）
var burned := 0                # 已烧完几炷

## 失守：难度 = 鬼占庙格后允许持续的轮数（0 = 踩上即败）
var breach_limit := 1
var breach_cd := -1            # <0 未失守；>=0 剩余可支撑轮数

var over := false
var won := false

var rng := RandomNumberGenerator.new()
var _next_ghost_id := 1

func new_game(schools: Array, p_breach_limit: int, seed: int) -> void:
	rng.seed = seed
	breach_limit = p_breach_limit
	# 三名弟子开局守北、西、东三座门
	var starts := [Board.GATES[0], Board.GATES[2], Board.GATES[3]]
	for i in schools.size():
		disciples.append(Disciple.new(i, schools[i], starts[i]))

# ------------------------------------------------------------ 查询

func ghost_by_id(gid: int) -> Ghost:
	for g in ghosts:
		if g.id == gid:
			return g
	return null

func disciple_by_id(did: int) -> Disciple:
	for d in disciples:
		if d.id == did:
			return d
	return null

func units_at(p: Vector2i) -> int:
	var n := 0
	for g in ghosts:
		if g.pos == p:
			n += 1
	for d in disciples:
		if d.pos == p:
			n += 1
	return n

func ghosts_at(p: Vector2i) -> Array[Ghost]:
	var out: Array[Ghost] = []
	for g in ghosts:
		if g.pos == p:
			out.append(g)
	return out

func ghost_on_censer() -> bool:
	return not ghosts_at(Board.CENSER).is_empty()

func manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

# ------------------------------------------------------------ 回合流程

## 起卦：翻开这一炷香要来的鬼，弟子行动点重置
func begin_round() -> Array:
	var ev: Array = [{"type": "round", "round": round + 1}]
	round += 1
	for d in disciples:
		d.ready()
	ev.append_array(_spawn_for_round())
	return ev

## 鬼动 + 燃香
func end_round() -> Array:
	var ev: Array = []
	ev.append_array(_ghost_phase())
	ev.append_array(_burn_incense(ev))
	return ev

## 寻路：朝香炉广场走一格（BFS 最短路径的第一步）。
## 场外的鬼（刚在牌坊起卦、还没进镇）第一步就是踏上对应的门格。
func step_toward_temple(from: Vector2i) -> Vector2i:
	if not Board.in_bounds(from):
		return Vector2i(clampi(from.x, 0, Board.W - 1), clampi(from.y, 0, Board.H - 1))
	var prev := {from: from}
	var frontier: Array[Vector2i] = [from]
	while not frontier.is_empty():
		var cur: Vector2i = frontier.pop_front()
		if cur == Board.CENSER:
			break
		for nb in Board.neighbors(cur):
			if not prev.has(nb):
				prev[nb] = cur
				frontier.append(nb)
	if not prev.has(Board.CENSER):
		return from
	# 回溯到第一步
	var node := Board.CENSER
	while prev[node] != from:
		node = prev[node]
	return node

func _ghost_phase() -> Array:
	var ev: Array = [{"type": "ghost_phase"}]
	for g in ghosts.duplicate():
		g.move_cd -= 1
		if g.move_cd > 0:
			continue  # 白僵这类慢鬼：还在跳
		var step := step_toward_temple(g.pos)
		g.move_cd = Defs.FORMS[g.clan][g.tier][2]
		if step == g.pos or units_at(step) >= Board.MAX_UNITS_PER_TILE:
			continue  # 无路或格子满了，堵着
		g.pos = step
		ev.append({"type": "ghost_move", "id": g.id, "to": step})
		if board.consume_trap(step):
			g.move_cd += 1
			ev.append({"type": "trapped", "id": g.id, "at": step})
		elif step == Board.POND:
			g.move_cd += 1  # 水塘阻滞
			ev.append({"type": "pond_slow", "id": g.id, "at": step})
	return ev

func _burn_incense(prev_ev: Array) -> Array:
	var ev: Array = []
	incense_left -= 1
	burned += 1
	ev.append({"type": "incense", "left": incense_left})
	# 建筑效果（设定书第 05 章 L1/L2 的业务含义）
	for h in Board.HOUSES:
		if ghosts_at(h).is_empty():
			if talismans < 18:
				talismans += 1
			ev.append({"type": "village", "tile": h})
		else:
			ev.append({"type": "village_fled", "tile": h})
	# 弟子回气与建筑加成
	for d in disciples:
		var gain := 2
		if board.is_good(d.pos):
			gain += 1
		if manhattan(d.pos, Board.TEMPLE) <= 1:
			gain += 1  # 城隍庙气运
			ev.append({"type": "aura", "disciple": d.id, "what": "城隍庙"})
		if d.pos == Board.SHOP:
			gain += 2  # 药铺
			ev.append({"type": "aura", "disciple": d.id, "what": "药铺"})
		if d.pos == Board.PAVILION:
			d.ap_bonus = 1  # 更亭鸣更：下回合 +1 行动
			ev.append({"type": "aura", "disciple": d.id, "what": "更亭"})
		var before := d.qi
		d.gain_qi(gain)
		if d.qi != before:
			ev.append({"type": "qi", "disciple": d.id, "qi": d.qi})
	# 升格轴：每烧完三炷，最低阶的鬼升一级
	if burned % 3 == 0:
		for g in ghosts:
			if g.tier == 0 and g.promote():
				ev.append({"type": "levelup", "id": g.id, "tier": g.tier})
	# 失守判定（香炉广场被占）
	if ghost_on_censer():
		if breach_limit == 0:
			return _lose(ev, "鬼闯入了城隍庙")
		if breach_cd < 0:
			breach_cd = breach_limit
			ev.append({"type": "breach", "rounds_left": breach_cd})
		else:
			breach_cd -= 1
			if breach_cd <= 0:
				return _lose(ev, "城隍庙失守")
			ev.append({"type": "breach", "rounds_left": breach_cd})
	else:
		breach_cd = -1  # 庙格清了，失守解除
	# 天亮
	if incense_left <= 0:
		over = true
		won = true
		ev.append({"type": "win"})
	return ev

func _lose(ev: Array, why: String) -> Array:
	over = true
	won = false
	ev.append({"type": "lose", "why": why})
	return ev

# ------------------------------------------------------------ 起卦刷鬼

func _spawn_for_round() -> Array:
	var ev: Array = []
	var count := 1 if round <= 8 else 2
	for i in count:
		var clan := _roll_clan()
		var tier := _roll_tier()
		var gate := _free_gate()
		if gate == Vector2i(-1, -1):
			continue
		# 起卦时鬼在牌坊外，第一动才踏进镇子（多给玩家一回合反应）
		var outward := Board.outward(gate)
		var pos := gate + outward
		var g := Ghost.new(_next_ghost_id, clan, tier, pos)
		_next_ghost_id += 1
		ghosts.append(g)
		ev.append({"type": "spawn", "id": g.id, "clan": clan, "tier": tier, "pos": pos, "gate": true})
	return ev

func _roll_clan() -> int:
	var r := rng.randf()
	var late := round > 8
	if late:
		if r < 0.40: return Defs.Clan.GUI
		if r < 0.70: return Defs.Clan.JING
		return Defs.Clan.SHI
	if r < 0.50: return Defs.Clan.GUI
	if r < 0.80: return Defs.Clan.JING
	return Defs.Clan.SHI

func _roll_tier() -> int:
	var r := rng.randf()
	if round <= 4:
		return 0
	if round <= 8:
		return 1 if r < 0.25 else 0
	return 1 if r < 0.5 else 0

func _free_gate() -> Vector2i:
	var order := Board.GATES.duplicate()
	for i in range(order.size() - 1, 0, -1):  # 种子内洗牌，保证可回放
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = order[i]
		order[i] = order[j]
		order[j] = tmp
	for g in order:
		if units_at(g) < Board.MAX_UNITS_PER_TILE:
			return g
	return Vector2i(-1, -1)
