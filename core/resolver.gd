class_name Resolver
## 吃进一个行动，吐出事件列表。校验失败只回一个 invalid 事件，不改状态。
## 表现层只消费事件；逻辑可以无头跑。

const RANGE := 1  # 所有法术射程：同格或四邻

static func _invalid(why: String) -> Array:
	return [{"type": "invalid", "why": why}]

static func _reach(s: GameState, d: Disciple, g: Ghost) -> bool:
	return s.manhattan(d.pos, g.pos) <= RANGE

## action = {"type", "disciple", "to"/"target", ...}
static func apply(s: GameState, action: Dictionary) -> Array:
	if s.over:
		return _invalid("对局已结束")
	var d := s.disciple_by_id(action.get("disciple", -1))
	if d == null:
		return _invalid("没有这名弟子")
	if d.ap <= 0:
		return _invalid("行动点不足")
	match action.type:
		"move": return _do_move(s, d, action)
		"zhenya": return _do_zhenya(s, d, action, 1, false)
		"wulei": return _do_zhenya(s, d, action, 3, true)
		"fengyin": return _do_fengyin(s, d, action)
		"chaodu": return _do_chaodu(s, d, action)
		"anhun": return _do_anhun(s, d, action)
		"kanyin": return _do_kanyin(s, d, action)
		"buzhen": return _do_buzhen(s, d, action)
		"xingqi": return _do_xingqi(s, d, action)
		"duangen": return _do_duangen(s, d, action)
	return _invalid("未知的行动")

# ------------------------------------------------------------ 行动

static func _do_move(s: GameState, d: Disciple, action: Dictionary) -> Array:
	var to: Vector2i = action.get("to", Vector2i(-9, -9))
	if s.manhattan(d.pos, to) != 1:
		return _invalid("只能走到相邻格")
	if s.units_at(to) >= Board.MAX_UNITS_PER_TILE:
		return _invalid("那一格挤满了（上限4个单位）")
	d.pos = to
	d.ap -= 1
	return [{"type": "move", "disciple": d.id, "to": to}]

static func _ghost_target(s: GameState, d: Disciple, action: Dictionary) -> Ghost:
	var g := s.ghost_by_id(action.get("target", -1))
	if g == null or not _reach(s, d, g):
		return null
	return g

static func _spend(s: GameState, d: Disciple, ap: int, qi: int = 0, fu: int = 0) -> Array:
	if d.ap < ap:
		return _invalid("行动点不足")
	if d.qi < qi:
		return _invalid("气不足")
	if s.talismans < fu:
		return _invalid("符不够")
	d.ap -= ap
	d.qi -= qi
	s.talismans -= fu
	return []

## 镇压（符箓的符 / 雷法的雷）。雷法：3 气、伤害3、不可连回合。
static func _do_zhenya(s: GameState, d: Disciple, action: Dictionary, dmg: int, is_lei: bool) -> Array:
	var g := _ghost_target(s, d, action)
	if g == null:
		return _invalid("目标不在射程内")
	if is_lei:
		if d.wulei_cd > 0:
			return _invalid("雷法尚在调息，不能连续两回合")
		var lack := _spend(s, d, 1, 3)
		if not lack.is_empty():
			return lack
		d.wulei_cd = 2
	else:
		var lack2 := _spend(s, d, 1, 0, 1)
		if not lack2.is_empty():
			return lack2
	# 相克矩阵：镇压 × 族
	match Defs.MATRIX[Defs.METHOD_ZHENYA][g.clan]:
		Defs.R.UPGRADE:
			if g.promote():
				return [{"type": "upgrade", "id": g.id, "tier": g.tier, "by": "镇压"}]
			# 到顶（煞）：压无可压，雷才真正落下
			g.hp -= dmg
			if g.hp <= 0:
				_remove_ghost(s, g)
				return [{"type": "kill", "id": g.id, "how": "镇压"}]
			return [{"type": "hurt", "id": g.id, "hp": g.hp}]
		Defs.R.SPLIT:
			return _split(s, g)
		_:
			return [{"type": "no_effect", "id": g.id, "why": "尸无痛觉，镇压无效"}]

## 镇压精怪：裂成两只小祟（格子装不下就少裂一只）
static func _split(s: GameState, g: Ghost) -> Array:
	var ev: Array = [{"type": "split", "id": g.id}]
	s.ghosts.erase(g)
	for i in 2:
		if s.units_at(g.pos) >= Board.MAX_UNITS_PER_TILE:
			break
		var baby := Ghost.new(s._next_ghost_id, Defs.Clan.JING, 0, g.pos)
		s._next_ghost_id += 1
		s.ghosts.append(baby)
		ev.append({"type": "spawn", "id": baby.id, "clan": Defs.Clan.JING, "tier": 0, "pos": g.pos, "gate": false})
	return ev

static func _do_fengyin(s: GameState, d: Disciple, action: Dictionary) -> Array:
	var g := _ghost_target(s, d, action)
	if g == null:
		return _invalid("目标不在射程内")
	var lack := _spend(s, d, 1, 0, 2)
	if not lack.is_empty():
		return lack
	if Defs.MATRIX[Defs.METHOD_FENGYIN][g.clan] == Defs.R.OK:
		var p := g.pos
		_remove_ghost(s, g)
		return [{"type": "sealed", "id": g.id, "at": p}]
	return [{"type": "no_effect", "id": g.id, "why": "符咒锁不住它"}]

## 堪舆·阵封：以阵代符，封印精怪，耗气不耗材
static func _do_kanyin(s: GameState, d: Disciple, action: Dictionary) -> Array:
	var g := _ghost_target(s, d, action)
	if g == null:
		return _invalid("目标不在射程内")
	if Defs.MATRIX[Defs.METHOD_FENGYIN][g.clan] != Defs.R.OK:
		return _invalid("阵锁不住它")
	var lack := _spend(s, d, 1, 2)
	if not lack.is_empty():
		return lack
	var p := g.pos
	_remove_ghost(s, g)
	return [{"type": "sealed", "id": g.id, "at": p}]

static func _do_chaodu(s: GameState, d: Disciple, action: Dictionary) -> Array:
	var g := _ghost_target(s, d, action)
	if g == null:
		return _invalid("目标不在射程内")
	if Defs.MATRIX[Defs.METHOD_CHAODU][g.clan] != Defs.R.OK:
		return _invalid("它无魂可度")
	var lack := _spend(s, d, 2, 2)
	if not lack.is_empty():
		return lack
	return _redeem(s, g, "超度")

static func _do_anhun(s: GameState, d: Disciple, action: Dictionary) -> Array:
	var g := _ghost_target(s, d, action)
	if g == null:
		return _invalid("目标不在射程内")
	if Defs.MATRIX[Defs.METHOD_CHAODU][g.clan] != Defs.R.OK:
		return _invalid("安魂只对鬼族有效")
	var lack := _spend(s, d, 1, 1)
	if not lack.is_empty():
		return lack
	if g.tier == 0:
		return _redeem(s, g, "安魂")
	if g.calm > 0:
		# 已安过魂，这次它肯听你说话了
		return _redeem(s, g, "安魂")
	g.calm = 1
	return [{"type": "calm", "id": g.id, "stacks": g.calm}]

static func _redeem(s: GameState, g: Ghost, how: String) -> Array:
	var p := g.pos
	_remove_ghost(s, g)
	if not s.board.is_good(p):
		s.board.good_spirits.append(p)
	return [{"type": "redeemed", "id": g.id, "how": how, "at": p}]

static func _do_buzhen(s: GameState, d: Disciple, action: Dictionary) -> Array:
	var to: Vector2i = action.get("to", Vector2i(-9, -9))
	if s.manhattan(d.pos, to) > RANGE or not Board.in_bounds(to):
		return _invalid("阵只能布在自身或相邻格")
	if s.board.has_trap(to):
		return _invalid("那里已经有阵了")
	var lack := _spend(s, d, 1, 2)
	if not lack.is_empty():
		return lack
	s.board.traps[to] = true
	return [{"type": "trap", "at": to}]

static func _do_xingqi(s: GameState, d: Disciple, action: Dictionary) -> Array:
	var t := s.disciple_by_id(action.get("target", d.id))
	if t == null or s.manhattan(d.pos, t.pos) > RANGE:
		return _invalid("行气对象须在邻位")
	if t.qi >= Disciple.QI_MAX:
		return _invalid("对方气已充满")
	d.ap -= 1
	t.gain_qi(2)
	return [{"type": "qi", "disciple": t.id, "qi": t.qi, "from": d.id}]

static func _do_duangen(s: GameState, d: Disciple, action: Dictionary) -> Array:
	var g := _ghost_target(s, d, action)
	if g == null:
		return _invalid("目标不在射程内")
	if Defs.MATRIX[Defs.METHOD_DUANGEN][g.clan] != Defs.R.OK:
		return _invalid("断根只对尸族有效")
	var used := "桃木钉"
	if g.pos == Board.WELL:
		used = "井水"  # 井台借势：《子不语》引到井里，不耗道具
	elif s.nails <= 0 and s.fire <= 0:
		return _invalid("桃木钉和火油都用完了")
	else:
		if s.nails > 0:
			s.nails -= 1
		else:
			s.fire -= 1
			used = "火油"
	d.ap -= 1
	var p := g.pos
	_remove_ghost(s, g)
	return [{"type": "duangen", "id": g.id, "at": p, "used": used}]

static func _remove_ghost(s: GameState, g: Ghost) -> void:
	s.ghosts.erase(g)
