class_name Board
## 形态三 · 不规则 12 格（设定书第 06 章）：4×4 去掉四角，
## 空处是竖直断面与黑雾，鬼和人都不通行。凹口即天然要害。

const W := 4
const H := 4
## 香炉广场（L4）：镇魂中枢，失败条件格，必须在中央
const CENSER := Vector2i(1, 1)
## 城隍庙（L2）：弟子气运所系，站庙格/相邻 +1 气
const TEMPLE := Vector2i(2, 2)
## 药铺（L2）：站上 +2 气；更亭（L2）：站上下回合 +1 行动
const SHOP := Vector2i(2, 1)
const PAVILION := Vector2i(0, 1)
## 民房（L2）：无鬼时村民献符，被占则逃散
const HOUSES := [Vector2i(1, 0), Vector2i(1, 2)]
## 水塘（L1）：鬼进入失去下次移动；井台（L1）：尸在此断根不耗道具
const POND := Vector2i(3, 2)
const WELL := Vector2i(1, 3)
## 四座鬼门（L4 牌坊）：北、南、西、东
const GATES := [Vector2i(2, 0), Vector2i(2, 3), Vector2i(0, 2), Vector2i(3, 1)]
const CUT_CORNERS := [Vector2i(0, 0), Vector2i(3, 0), Vector2i(0, 3), Vector2i(3, 3)]
const MAX_UNITS_PER_TILE := 4  # 设定书：一格最多 4 个单位

## 善灵驻守的格子（超度成功的鬼归化于此）
var good_spirits: Array[Vector2i] = []
## 阵法：{格子: 是否已触发}
var traps: Dictionary = {}

static func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.x < W and p.y >= 0 and p.y < H

static func is_walkable(p: Vector2i) -> bool:
	return in_bounds(p) and not (p in CUT_CORNERS)

## 门朝向：贴在地图哪条边，就往哪个方向出镇
static func outward(gate: Vector2i) -> Vector2i:
	if gate.y == 0:
		return Vector2i(0, -1)
	if gate.y == H - 1:
		return Vector2i(0, 1)
	if gate.x == 0:
		return Vector2i(-1, 0)
	return Vector2i(1, 0)

static func neighbors(p: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if is_walkable(p + d):
			out.append(p + d)
	return out

func is_good(p: Vector2i) -> bool:
	return p in good_spirits

func has_trap(p: Vector2i) -> bool:
	return traps.has(p)

## 拿走并返回某格的阵（鬼踩上时调用）
func consume_trap(p: Vector2i) -> bool:
	return traps.erase(p)
