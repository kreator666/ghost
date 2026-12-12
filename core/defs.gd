class_name Defs
## 静态数值表：族、形态、门派、相克矩阵。
## 逻辑层只读这里，不写死任何规则。

enum Clan { GUI, JING, SHI }  # 鬼 / 精怪 / 尸（魇族 v2）

const CLAN_NAME := {Clan.GUI: "鬼", Clan.JING: "精怪", Clan.SHI: "尸"}

## 形态表：[名称, 血量, 每几回合移动一次]
## 各族第三档（煞/大妖/飞僵）数据预留，demo 不刷。
const FORMS := {
	Clan.GUI: [["新鬼", 2, 1], ["厉鬼", 3, 1], ["煞", 5, 1]],
	Clan.JING: [["祟", 2, 1], ["精", 4, 1], ["大妖", 6, 1]],
	Clan.SHI: [["白僵", 3, 2], ["毛僵", 5, 1], ["飞僵", 4, 1]],
}

const FORM_COLOR := {
	Clan.GUI: Color("7e9ba6"),   # 冤魂 青灰
	Clan.JING: Color("4a6b3e"),  # 精祟 墨绿
	Clan.SHI: Color("d8d2c4"),   # 尸 纸白（近）
}

enum School { FULU, LEIFA, NEIDAN, ZHAIJIAO, KANYU, ZHUYOU }

const SCHOOL_NAME := {
	School.FULU: "符箓", School.LEIFA: "雷法", School.NEIDAN: "内丹",
	School.ZHAIJIAO: "斋醮", School.KANYU: "堪舆", School.ZHUYOU: "祝由",
}

const SCHOOL_DESC := {
	School.FULU: "镇压(1符)/封印(2符)，射程1，最全能也最耗材",
	School.LEIFA: "五雷：伤害3的镇压，耗3气，不能连回合用",
	School.NEIDAN: "行气：给邻位弟子回2气",
	School.ZHAIJIAO: "超度：送鬼族，该格化善灵回气，2AP",
	School.KANYU: "阵封：封印精怪(2气)；布阵困住进入该格的第一只鬼",
	School.ZHUYOU: "安魂：超度鬼族；厉鬼需先安魂一次",
}

## 相克矩阵：手法 × 族 → 结果
## OK 正解 / NONE 无效 / UPGRADE 当场升级（堕落） / SPLIT 分裂
enum R { OK, NONE, UPGRADE, SPLIT }

const METHOD_ZHENYA := 0   # 镇压：符箓符、雷法雷
const METHOD_FENGYIN := 1  # 封印：符箓
const METHOD_CHAODU := 2   # 超度：斋醮、祝由
const METHOD_DUANGEN := 3  # 断根：道具

const METHOD_NAME := {
	METHOD_ZHENYA: "镇压", METHOD_FENGYIN: "封印",
	METHOD_CHAODU: "超度", METHOD_DUANGEN: "断根",
}

## 行：手法；列：Clan
const MATRIX := [
	[ R.UPGRADE, R.SPLIT, R.NONE ],   # 镇压：鬼升级、精怪分裂、尸无痛觉
	[ R.NONE, R.OK, R.NONE ],          # 封印：只锁精怪
	[ R.OK, R.NONE, R.NONE ],          # 超度：只度鬼
	[ R.NONE, R.NONE, R.OK ],          # 断根：只断尸
]
