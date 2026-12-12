class_name Ghost
## 鬼：族 + 形态档位。纯数据。

var id: int
var clan: Defs.Clan
var tier: int          # 0 低 / 1 中 /（2 高，预留）
var hp: int
var pos: Vector2i
var move_cd: int = 0   # >0 表示还要等几回合才能动（白僵为 2）
var calm: int = 0      # 祝由安魂层数：厉鬼需先安魂一次才肯被度

func _init(p_id: int, p_clan: Defs.Clan, p_tier: int, p_pos: Vector2i) -> void:
	id = p_id
	clan = p_clan
	tier = p_tier
	pos = p_pos
	hp = max_hp()
	move_cd = Defs.FORMS[clan][tier][2]

func name() -> String:
	return Defs.FORMS[clan][tier][0]

func max_hp() -> int:
	return Defs.FORMS[clan][tier][1]

## 升格 / 堕落共用：升一档（到顶不动），血量回满
func promote() -> bool:
	if tier >= Defs.FORMS[clan].size() - 1:
		return false
	tier += 1
	hp = max_hp()
	move_cd = Defs.FORMS[clan][tier][2]
	return true

func alive() -> bool:
	return hp > 0
