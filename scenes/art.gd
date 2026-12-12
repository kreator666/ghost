class_name Art
## 程序化生成全部占位美术：皮影平涂、无渐变、五色。
## 1 米 = 40 px（设定书第 04 章）。真实素材就绪后整文件替换即可。

const ZHU := Color("b23a2e")   # 朱砂红
const ZHE := Color("c08a4e")   # 赭石
const INDIGO := Color("3d5a73") # 靛蓝
const INK := Color("1b1815")    # 墨黑
const PAPER := Color("e9dfcc")  # 纸白
const GREY := Color("7e9ba6")   # 冤魂青灰
const GREEN := Color("4a6b3e")  # 精祟墨绿

const PX_PER_M := 40.0
const GHOST_W := 96
const GHOST_H := 160
const DISC_W := 96
const DISC_H := 128

const SCHOOL_SASH := {
	Defs.School.FULU: ZHU,
	Defs.School.LEIFA: INDIGO,
	Defs.School.NEIDAN: GREY,
	Defs.School.ZHAIJIAO: ZHE,
	Defs.School.KANYU: PAPER,
	Defs.School.ZHUYOU: GREEN,
}

# ------------------------------------------------------------ 基础图元

static func _img(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img

static func _circle(img: Image, cx: float, cy: float, r: float, c: Color) -> void:
	var x0 := maxi(0, int(cx - r))
	var x1 := mini(img.get_width() - 1, int(cx + r) + 1)
	var y0 := maxi(0, int(cy - r))
	var y1 := mini(img.get_height() - 1, int(cy + r) + 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if Vector2(x, y).distance_to(Vector2(cx, cy)) <= r:
				img.set_pixel(x, y, c)

static func _ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	var x0 := maxi(0, int(cx - rx))
	var x1 := mini(img.get_width() - 1, int(cx + rx) + 1)
	var y0 := maxi(0, int(cy - ry))
	var y1 := mini(img.get_height() - 1, int(cy + ry) + 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var dx := (x - cx) / rx
			var dy := (y - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				img.set_pixel(x, y, c)

static func _rect(img: Image, x0: float, y0: float, x1: float, y1: float, c: Color) -> void:
	for y in range(maxi(0, int(y0)), mini(img.get_height(), int(y1) + 1)):
		for x in range(maxi(0, int(x0)), mini(img.get_width(), int(x1) + 1)):
			img.set_pixel(x, y, c)

## 梯形（皮影关节常用）
static func _trap(img: Image, cx: float, y0: float, y1: float, w0: float, w1: float, c: Color) -> void:
	for y in range(maxi(0, int(y0)), mini(img.get_height(), int(y1) + 1)):
		var t := inverse_lerp(y0, y1, y)
		var w := lerpf(w0, w1, t)
		for x in range(maxi(0, int(cx - w / 2)), mini(img.get_width(), int(cx + w / 2) + 1)):
			img.set_pixel(x, y, c)

static func _poly(img: Image, pts: PackedVector2Array, c: Color) -> void:
	var minx := 1e9
	var maxx := -1e9
	var miny := 1e9
	var maxy := -1e9
	for p in pts:
		minx = minf(minx, p.x); maxx = maxf(maxx, p.x)
		miny = minf(miny, p.y); maxy = maxf(maxy, p.y)
	for y in range(maxi(0, int(miny)), mini(img.get_height() - 1, int(maxy) + 1)):
		for x in range(maxi(0, int(minx)), mini(img.get_width() - 1, int(maxx) + 1)):
			if Geometry2D.is_point_in_polygon(Vector2(x, y), pts):
				img.set_pixel(x, y, c)

static func _tex(img: Image) -> ImageTexture:
	return ImageTexture.create_from_image(img)

# ------------------------------------------------------------ 单位贴片

## 鬼贴片：优先用设定书概念立绘抠图（assets/units），缺文件时回退程序绘制
const GHOST_UNIT_FILES := {
	"0_0": "ghost_gui", "0_1": "ghost_gui_t1", "0_2": "ghost_sha",
	"1_0": "ghost_sui", "1_1": "ghost_sui_t1", "1_2": "ghost_sui_t1",
	"2_0": "shi_bai", "2_1": "shi_mao", "2_2": "shi_fei",
}
const DISC_UNIT_FILES := {
	Defs.School.FULU: "disc_fulu", Defs.School.LEIFA: "disc_leifa",
	Defs.School.NEIDAN: "disc_neidan", Defs.School.ZHAIJIAO: "disc_zhaijiao",
	Defs.School.KANYU: "disc_kanyu", Defs.School.ZHUYOU: "disc_zhuyou",
}

static func _unit_tex(file: String) -> Texture2D:
	var t: Texture2D = load("res://assets/units/%s.png" % file)
	return t

static func ghost_texture(clan: int, tier: int) -> Texture2D:
	var file: String = GHOST_UNIT_FILES.get("%d_%d" % [clan, mini(tier, 2)], "")
	if file != "":
		var t := _unit_tex(file)
		if t:
			return t
	return _procedural_ghost_texture(clan, tier)

static func disciple_texture(school: int) -> Texture2D:
	var t := _unit_tex(DISC_UNIT_FILES.get(school, "disc_fulu"))
	if t:
		return t
	return _procedural_disciple_texture(school)

static func _procedural_ghost_texture(clan: int, tier: int) -> ImageTexture:
	var img := _img(GHOST_W, GHOST_H)
	var cx: float = GHOST_W / 2.0
	var tall: float = [80.0, 104.0, 128.0][tier]
	var top: float = GHOST_H - tall  # 贴地平铺：底部对齐
	match clan:
		Defs.Clan.GUI:
			# 冤魂：兜帽幽影，下摆烟化
			_trap(img, cx, top + tall * 0.30, GHOST_H - 1, tall * 0.62, tall * 0.18, GREY)
			_circle(img, cx, top + tall * 0.22, tall * 0.22, GREY)
			_circle(img, cx - tall * 0.11, top + tall * 0.20, tall * 0.035, ZHU)
			_circle(img, cx + tall * 0.11, top + tall * 0.20, tall * 0.035, ZHU)
			if tier >= 1:  # 厉鬼长角
				_poly(img, PackedVector2Array([Vector2(cx - tall*0.14, top + tall*0.12), Vector2(cx - tall*0.24, top), Vector2(cx - tall*0.04, top + tall*0.10)]), GREY)
				_poly(img, PackedVector2Array([Vector2(cx + tall*0.14, top + tall*0.12), Vector2(cx + tall*0.24, top), Vector2(cx + tall*0.04, top + tall*0.10)]), GREY)
			if tier >= 2:  # 煞：朱砂裂纹
				for i in 4:
					var y: float = top + tall * (0.3 + 0.14 * i)
					_rect(img, cx - tall*0.05, y, cx + tall*0.05, y + 2, ZHU)
		Defs.Clan.JING:
			# 精怪：团身、枝角、赭石腹斑（镂空感用透明圆抠）
			var body := GREEN
			_ellipse(img, cx, top + tall * 0.55, tall * 0.30, tall * 0.38, body)
			_circle(img, cx, top + tall * 0.22, tall * 0.20, body)
			for sgn in [-1.0, 1.0]:  # 枝角
				_poly(img, PackedVector2Array([
					Vector2(cx + sgn*tall*0.08, top + tall*0.12),
					Vector2(cx + sgn*tall*0.30, top - tall*0.06),
					Vector2(cx + sgn*tall*0.22, top + tall*0.16),
				]), body)
			_ellipse(img, cx, top + tall * 0.60, tall * 0.15, tall * 0.20, ZHE)
			_circle(img, cx - tall * 0.08, top + tall * 0.20, tall * 0.03, PAPER)
			_circle(img, cx + tall * 0.08, top + tall * 0.20, tall * 0.03, PAPER)
		Defs.Clan.SHI:
			# 僵尸：直身、双臂前伸、额贴黄符
			var robe := PAPER if tier == 0 else Color("c9c0aa")
			_rect(img, cx - tall*0.16, top + tall*0.28, cx + tall*0.16, GHOST_H - 1, robe)
			_rect(img, cx - tall*0.10, top + tall*0.08, cx + tall*0.10, top + tall*0.30, robe)
			_rect(img, cx - tall*0.13, top, cx + tall*0.13, top + tall*0.10, INK)  # 帽
			_rect(img, cx - tall*0.05, top + tall*0.14, cx + tall*0.05, top + tall*0.24, ZHE)  # 符
			_rect(img, cx - tall*0.16, top + tall*0.38, cx + tall*0.30, top + tall*0.44, robe)  # 前伸臂
			if tier >= 1:  # 毛僵：墨绿毛边
				for i in 6:
					var y2: float = top + tall * (0.30 + 0.11 * i)
					_rect(img, cx - tall*0.20, y2, cx - tall*0.16, y2 + 3, GREEN)
	return _tex(img)

static func _procedural_disciple_texture(school: int) -> ImageTexture:
	var img := _img(DISC_W, DISC_H)
	var cx: float = DISC_W / 2.0
	var tall: float = 120.0  # 3m 画布，人 1.7m ≈ 68px 居中偏下
	var top := DISC_H - tall
	var sash: Color = SCHOOL_SASH[school]
	# 宽袖道袍
	_trap(img, cx, top + tall * 0.30, DISC_H - 1, tall * 0.52, tall * 0.30, PAPER)
	_poly(img, PackedVector2Array([  # 左袖
		Vector2(cx - tall*0.10, top + tall*0.36),
		Vector2(cx - tall*0.30, top + tall*0.62),
		Vector2(cx - tall*0.20, top + tall*0.66),
		Vector2(cx - tall*0.06, top + tall*0.46),
	]), PAPER)
	_poly(img, PackedVector2Array([  # 右袖
		Vector2(cx + tall*0.10, top + tall*0.36),
		Vector2(cx + tall*0.30, top + tall*0.62),
		Vector2(cx + tall*0.20, top + tall*0.66),
		Vector2(cx + tall*0.06, top + tall*0.46),
	]), PAPER)
	# 腰带 = 门派色
	_rect(img, cx - tall*0.22, top + tall*0.52, cx + tall*0.22, top + tall*0.58, sash)
	# 头与冠
	_circle(img, cx, top + tall * 0.20, tall * 0.11, PAPER)
	_rect(img, cx - tall*0.05, top + tall*0.04, cx + tall*0.05, top + tall*0.12, INK)
	_rect(img, cx - tall*0.09, top + tall*0.11, cx + tall*0.09, top + tall*0.135, INK)
	return _tex(img)

## 善灵：淡白小影，驻守格子
static func good_spirit_texture() -> ImageTexture:
	var img := _img(64, 96)
	_trap(img, 32, 30, 95, 34, 12, Color(0.92, 0.90, 0.82, 0.85))
	_circle(img, 32, 22, 11, Color(0.92, 0.90, 0.82, 0.85))
	return _tex(img)

## 血条底 + 朱砂填充（按 hp 比例裁宽）
static func hp_bar_texture(frac: float, color: Color) -> ImageTexture:
	var img := _img(40, 6)
	_rect(img, 0, 0, 39, 5, Color(0, 0, 0, 0.55))
	_rect(img, 1, 1, 1 + 38 * clampf(frac, 0.0, 1.0), 4, color)
	return _tex(img)

## 格子描边环：可行动/选中提示，硬边平涂
static func tile_ring_texture(c: Color, size_px: int = 128, thick: float = 5.0) -> ImageTexture:
	var img := _img(size_px, size_px)
	var r_out := size_px / 2.0 - 2.0
	var r_in := r_out - thick
	var c2 := c
	_circle(img, size_px / 2.0, size_px / 2.0, r_out, c2)
	_circle(img, size_px / 2.0, size_px / 2.0, r_in, Color(0, 0, 0, 0))
	return _tex(img)

## 地面光斑：平涂同心环，低透明
static func light_patch_texture(radius_px: int) -> ImageTexture:
	var img := _img(radius_px * 2, radius_px * 2)
	for i in 3:
		var r := radius_px * (1.0 - 0.3 * i)
		var a := 0.10 - 0.03 * i
		_circle(img, radius_px, radius_px, r, Color(0.94, 0.83, 0.55, a))
	return _tex(img)
