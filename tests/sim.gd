extends SceneTree
## 无头模拟：随机 + 启发式策略各跑 N 局。
## 校验不变量、必定终局、胜率 sanity。跑法：
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/sim.gd

var GAMES := 200
const MAX_ROUNDS := 60

var _failures := 0
var _breach := 1

func _init() -> void:
	var env := OS.get_environment("SIM_GAMES")
	if env != "":
		GAMES = env.to_int()
	var breach := OS.get_environment("SIM_BREACH")
	if breach != "":
		_breach = breach.to_int()
	var teams: Array = [
		[Defs.School.FULU, Defs.School.ZHAIJIAO, Defs.School.KANYU],
		[Defs.School.FULU, Defs.School.ZHUYOU, Defs.School.NEIDAN],
		[Defs.School.LEIFA, Defs.School.ZHAIJIAO, Defs.School.KANYU],
		[Defs.School.FULU, Defs.School.LEIFA, Defs.School.ZHUYOU],
	]
	print("== 启发式策略 ==")
	var policy := OS.get_environment("SIM_POLICY")
	for t in teams:
		if policy == "" or policy == "smart":
			_run_batch(t, false)
	print("== 随机策略（不变量 fuzz） ==")
	for t in teams:
		if policy == "" or policy == "random":
			_run_batch(t, true)
	if _failures > 0:
		printerr("FAILURES: ", _failures)
		quit(1)
	print("ALL OK")
	quit(0)

func _run_batch(team: Array, random: bool) -> void:
	var wins := 0
	var losses := 0
	var rounds_sum := 0
	var spawned_sum := 0
	var lose_reasons := {}
	for seed in GAMES:
		var s := GameState.new()
		s.new_game(team, _breach, seed * 7919 + 13)
		var result := _play(s, random)
		if result == "win":
			wins += 1
		elif result == "lose":
			losses += 1
		else:
			_failures += 1
		rounds_sum += s.round
		spawned_sum += s._next_ghost_id - 1
		if not s.won:
			lose_reasons["失守"] = lose_reasons.get("失守", 0) + 1
	var tag := "random" if random else "smart  "
	print("%s %s -> 胜 %d / 负 %d / %d局 | 平均存活 %.1f 炷香 | 场均刷鬼 %.1f" % [
		tag, _team_name(team), wins, losses, GAMES,
		float(rounds_sum) / GAMES, float(spawned_sum) / GAMES])

func _team_name(team: Array) -> String:
	var names: Array = []
	for s in team:
		names.append(Defs.SCHOOL_NAME[s])
	return "/".join(names)

func _play(s: GameState, random: bool) -> String:
	var rounds := 0
	while not s.over and rounds < MAX_ROUNDS:
		rounds += 1
		for ev in s.begin_round():
			pass
		_player_phase(s, random)
		for ev in s.end_round():
			pass
		_check_invariants(s)
		if s.over:
			break
	if not s.over:
		printerr("局未终了")
		return "stuck"
	return "win" if s.won else "lose"

func _player_phase(s: GameState, random: bool) -> void:
	for d in s.disciples:
		var guard := 0
		while d.ap > 0 and guard < 4:
			guard += 1
			var action := _choose(s, d, random)
			if action.is_empty():
				break
			Resolver.apply(s, action)

func _choose(s: GameState, d: Disciple, random: bool) -> Dictionary:
	if random:
		return _random_action(s, d)
	return _smart_action(s, d)

func _random_action(s: GameState, d: Disciple) -> Dictionary:
	var options: Array = []
	for g in s.ghosts:
		if s.manhattan(d.pos, g.pos) <= 1:
			options.append({"type": ["zhenya", "fengyin", "chaodu", "anhun", "duangen"].pick_random(), "disciple": d.id, "target": g.id})
	for nb in Board.neighbors(d.pos):
		if s.units_at(nb) < Board.MAX_UNITS_PER_TILE:
			options.append({"type": "move", "disciple": d.id, "to": nb})
	options.append({"type": "move", "disciple": d.id, "to": d.pos})  # 故意造非法行动测校验
	options.append({"type": "buzhen", "disciple": d.id, "to": d.pos})
	options.append({"type": "xingqi", "disciple": d.id, "target": d.id})
	return options.pick_random()

## 启发式：能用正解就打；够不着就追；追不着回自己的牌坊位驻守。
## 驻守三门 + 庙格一格范围兜底，是这版 AI 的基本盘。
func _smart_action(s: GameState, d: Disciple) -> Dictionary:
	var targets := s.ghosts.duplicate()
	targets.sort_custom(func(a: Ghost, b: Ghost) -> bool:
		return _dist_to_temple(s, a) < _dist_to_temple(s, b))
	for g in targets:
		var reach := s.manhattan(d.pos, g.pos) <= 1
		var act := _correct_method(s, d, g)
		if reach and not act.is_empty():
			return act
	if targets.is_empty():
		return _go_home(s, d)
	# 最近的鬼太远（>2 步才够得着）：回驻守位等它来
	var goal: Ghost = targets[0]
	if s.manhattan(d.pos, goal.pos) > 2:
		return _go_home(s, d)
	return _step_toward(s, d, goal.pos)

func _home(s: GameState, d: Disciple) -> Vector2i:
	# 驻守北、西、南三门（东门路由药铺丁字格兜底巡逻）
	return [Board.GATES[0], Board.GATES[2], Board.GATES[1]][d.id]

func _go_home(s: GameState, d: Disciple) -> Dictionary:
	if d.pos == _home(s, d):
		return {}
	return _step_toward(s, d, _home(s, d))

func _step_toward(s: GameState, d: Disciple, goal: Vector2i) -> Dictionary:
	var best: Vector2i = d.pos
	var best_d := s.manhattan(d.pos, goal)
	for nb in Board.neighbors(d.pos):
		if s.units_at(nb) >= Board.MAX_UNITS_PER_TILE:
			continue
		var dd := s.manhattan(nb, goal)
		if dd < best_d:
			best_d = dd
			best = nb
	if best == d.pos:
		return {}
	return {"type": "move", "disciple": d.id, "to": best}

func _dist_to_temple(s: GameState, g: Ghost) -> int:
	if Board.in_bounds(g.pos):
		return s.manhattan(g.pos, Board.CENSER)
	return s.manhattan(g.pos, Board.CENSER) + 1  # 场外：折算

## 弟子对这只鬼的正解；无解返回 {}
func _correct_method(s: GameState, d: Disciple, g: Ghost) -> Dictionary:
	match g.clan:
		Defs.Clan.GUI:
			if d.school == Defs.School.ZHAIJIAO and d.ap >= 2 and d.qi >= 2:
				return {"type": "chaodu", "disciple": d.id, "target": g.id}
			if d.school == Defs.School.ZHUYOU and d.qi >= 1:
				return {"type": "anhun", "disciple": d.id, "target": g.id}
		Defs.Clan.JING:
			if d.school == Defs.School.FULU and s.talismans >= 2:
				return {"type": "fengyin", "disciple": d.id, "target": g.id}
			if d.school == Defs.School.KANYU and d.qi >= 2:
				return {"type": "kanyin", "disciple": d.id, "target": g.id}
		Defs.Clan.SHI:
			if s.nails + s.fire > 0:
				return {"type": "duangen", "disciple": d.id, "target": g.id}
	return {}

func _check_invariants(s: GameState) -> void:
	if s.incense_left < 0 or s.incense_left > GameState.INCENSE_TOTAL:
		_failures += 1
		printerr("香数越界: ", s.incense_left)
	for p in Board.GATES + [Board.TEMPLE]:
		if s.units_at(p) > Board.MAX_UNITS_PER_TILE:
			_failures += 1
			printerr("格子超载: ", p, " -> ", s.units_at(p))
	for g in s.ghosts:
		if g.hp <= 0:
			_failures += 1
			printerr("死鬼还在场上")
		if g.pos.x < -1 or g.pos.y < -1 or g.pos.x > Board.W or g.pos.y > Board.H:
			_failures += 1
			printerr("鬼跑出界: ", g.pos)
	if s.talismans < 0 or s.nails < 0 or s.fire < 0 or s.talismans > GameState.START_TALISMANS:
		_failures += 1
		printerr("资源越界")
	for d in s.disciples:
		if d.qi < 0 or d.qi > Disciple.QI_MAX or d.ap < 0 or d.ap > Disciple.AP_PER_TURN:
			_failures += 1
			printerr("弟子资源越界: id=%d qi=%d ap=%d school=%s round=%d" % [d.id, d.qi, d.ap, d.name(), s.round])
