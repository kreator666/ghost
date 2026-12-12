class_name Disciple
## 弟子：门派 + 资源。纯数据。

var id: int
var school: Defs.School
var pos: Vector2i
var qi: int = 4
const QI_MAX := 5
const AP_PER_TURN := 2

var ap: int = AP_PER_TURN
var ap_bonus: int = 0   # 更亭鸣更：下回合额外行动点
var wulei_cd: int = 0   # 雷法：不能连续两回合放雷

func _init(p_id: int, p_school: Defs.School, p_pos: Vector2i) -> void:
	id = p_id
	school = p_school
	pos = p_pos

func name() -> String:
	return Defs.SCHOOL_NAME[school]

func ready() -> void:
	ap = AP_PER_TURN + ap_bonus
	ap_bonus = 0
	if wulei_cd > 0:
		wulei_cd -= 1

func gain_qi(n: int) -> void:
	qi = mini(qi + n, QI_MAX)
