extends Node3D
class_name BoardView
## 设定书第 05 章四层结构组装：
##   L1 地基砖（素土/水塘）垫底；L3 街巷件（3m 石板路）连门到广场；
##   L2 建筑挂格后缘；L4 香炉广场居中、牌坊挂外露边。
## 每个模块的业务逻辑含义见 core/board.gd 的常量注释。

const TILE := 10.0
const TILE_LABELS := true  # 调试：给每个大地块标号

## L1 铺法：素土打底；门到香炉的巷子用 L1 街砖（直巷/丁字，方形俯视可旋转），
## 东南角水塘（鬼入水塘失去下次移动）。L3 厚台街件留给跨空档/长街场景。
const TILE_KIND := {
	Vector2i(3, 2): ["shuitang", 0],   # 水塘
	Vector2i(2, 0): ["zhixiang", 0],   # 北门巷
	Vector2i(2, 1): ["dingzi", 0],     # 丁字：北-东-西 接香炉
	Vector2i(3, 1): ["zhixiang", 90],  # 东门巷
	Vector2i(0, 2): ["zhixiang", 90],  # 西门巷
	Vector2i(1, 2): ["dingzi", 90],    # 丁字：西-南-北 接香炉
	Vector2i(2, 3): ["zhixiang", 0],   # 南门巷
	Vector2i(1, 3): ["zhixiang", 0],   # 南路北段
}

## L2 建筑：挂格后缘（业务含义见 board.gd）
const BUILDING_TILES := {
	Board.TEMPLE: "bld_temple",
	Board.SHOP: "bld_shop",
	Board.PAVILION: "bld_pavilion",
	Board.HOUSES[0]: "bld_house",
	Board.HOUSES[1]: "bld_wallhouse",
}

## 调试标号名称
const TILE_NAMES := {
	Board.CENSER: "香炉",
	Board.TEMPLE: "城隍庙",
	Board.GATES[0]: "北门", Board.GATES[1]: "南门",
	Board.GATES[2]: "西门", Board.GATES[3]: "东门",
	Board.SHOP: "药铺", Board.PAVILION: "更亭",
	Board.HOUSES[0]: "民房", Board.HOUSES[1]: "民房",
	Board.POND: "水塘", Board.WELL: "井台",
}

var highlights := {}
var decals := {}
var _tile_tex := {}

static func tile_origin(p: Vector2i) -> Vector3:
	return Vector3((p.x - 1.5) * TILE, 0.0, (p.y - 1.5) * TILE)

func _tex(name: String) -> Texture2D:
	if not _tile_tex.has(name):
		_tile_tex[name] = load("res://assets/tiles/%s.png" % name)
	return _tile_tex[name]

func _mat(c: Color, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c, alpha)
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _box(root: Node3D, pos: Vector3, size: Vector3, c: Color, alpha: float = 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = _mat(c, alpha)
	mi.position = pos
	root.add_child(mi)
	return mi

func build(root: Node3D) -> void:
	# 底层一整块大地画布：去角处露出断面与黑雾（设定书形态三）
	var base := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(Board.W * TILE + 0.4, 3.0, Board.H * TILE + 0.4)
	base.mesh = box
	var side := StandardMaterial3D.new()
	side.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	side.albedo_color = Color("4a382a")   # 断面土壁
	base.material_override = side
	base.position.y = -1.7
	root.add_child(base)
	# 顶面单独压一块近黑的薄板 = 雾底
	var mist := MeshInstance3D.new()
	var mbox := BoxMesh.new()
	mbox.size = Vector3(Board.W * TILE + 0.36, 0.3, Board.H * TILE + 0.36)
	mist.mesh = mbox
	var top := StandardMaterial3D.new()
	top.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	top.albedo_color = Color("0d0a08")
	mist.material_override = top
	mist.position.y = -0.32
	root.add_child(mist)
	# L1 地基砖
	for y in Board.H:
		for x in Board.W:
			var p := Vector2i(x, y)
			if Board.is_walkable(p):
				_build_tile(root, p)
	# L4 香炉广场（中央）：地台也按 L2 规则往后缘挂，前场留给站位
	_place_iso_sprite(root, "l4_censer", tile_origin(Board.CENSER) + Vector3(-0.8, 0, -0.8))
	# L1 井台道具（摆在南路西侧，不占街）
	_place_iso_sprite(root, "tile_well", tile_origin(Board.WELL) + Vector3(-2.8, 0, 0), 0.55)
	# L2 建筑挂后缘
	for p in BUILDING_TILES.keys():
		var pos := tile_origin(p) + Vector3(-1.3, 0, -1.3)
		_place_iso_sprite(root, BUILDING_TILES[p], pos)
	# L4 牌坊挂门外的外露边中点
	for gate in Board.GATES:
		_build_paifang(root, gate)
	if TILE_LABELS:
		_build_labels(root)

func _build_tile(root: Node3D, p: Vector2i) -> void:
	_box(root, tile_origin(p) + Vector3(0, -0.32, 0), Vector3(TILE, 0.4, TILE), Color("232d38"))
	var kind: Array = TILE_KIND.get(p, ["sutu", 0])
	var plate := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(TILE, 0.12, TILE)
	plate.mesh = box
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _tex(kind[0])
	plate.material_override = m
	plate.rotation_degrees = Vector3(0, kind[1], 0)
	# 顶面沉到 -0.04：单位贴片的脚在 y=0，避免与地面 z-fighting
	plate.position = tile_origin(p) + Vector3(0, -0.10, 0)
	root.add_child(plate)

func _build_paifang(root: Node3D, gate: Vector2i) -> void:
	var outward := Board.outward(gate)
	var pos := tile_origin(gate) + Vector3(outward.x, 0, outward.y) * 3.4
	var sp := _place_iso_sprite(root, "bld_paifang", pos)
	if outward.y > 0 or outward.x > 0:  # 南、东两门用镜像
		sp.flip_h = true

## 等距贴片：永远面向相机（相机不旋转），底座底边落在 y=0。
## 固定 45° 相机下的正确遮挡 = 画家算法：按地面深度 (x+z) 显式排渲染序，
## 否则透明贴片按"包围盒中心"排序，高建筑会因为中心在天上的而盖住近处的人。
static func depth_priority(world_pos: Vector3) -> int:
	return int((world_pos.x + world_pos.z) * 2.0) + 60

static func sprite_mat(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# 覆盖材质必须自带 billboard：Sprite3D 的朝向由材质的 billboard_mode 实现
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	return m

func _place_iso_sprite(root: Node3D, file: String, pos: Vector3, scale: float = 1.0) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.texture = load("res://assets/units/%s.png" % file)
	sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sp.pixel_size = 1.0 / 40.0 * scale
	sp.offset.y = sp.texture.get_height() / 2.0
	sp.position = pos
	sp.material_override = sprite_mat(sp.texture)
	sp.material_override.render_priority = depth_priority(pos)
	root.add_child(sp)
	return sp

func _build_labels(root: Node3D) -> void:
	for y in Board.H:
		for x in Board.W:
			var p := Vector2i(x, y)
			if not Board.is_walkable(p):
				continue
			var label := Label3D.new()
			var nm: String = TILE_NAMES.get(p, "")
			label.text = "(%d,%d)%s" % [x, y, (" " + nm) if nm != "" else ""]
			label.pixel_size = 0.02
			label.modulate = Color(1, 1, 1, 0.55)
			label.position = tile_origin(p) + Vector3(-3.6, 0.2, 3.2)
			root.add_child(label)

# ------------------------------------------------------------ 高亮与贴片

func set_highlight(p: Vector2i, c: Color) -> void:
	clear_highlight(p)
	var holder := Node3D.new()
	var ring := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(TILE - 0.7, TILE - 0.7)
	ring.mesh = plane
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = Art.tile_ring_texture(c)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = m
	ring.position.y = 0.03
	holder.add_child(ring)
	var fill := MeshInstance3D.new()
	var plane2 := PlaneMesh.new()
	plane2.size = Vector2(TILE - 1.2, TILE - 1.2)
	fill.mesh = plane2
	fill.material_override = _mat(c, 0.13)
	fill.position.y = 0.02
	holder.add_child(fill)
	holder.position = tile_origin(p)
	add_child(holder)
	highlights[p] = holder

func clear_highlight(p: Vector2i) -> void:
	if highlights.has(p):
		highlights[p].queue_free()
		highlights.erase(p)

func clear_all_highlights() -> void:
	for p in highlights.keys():
		clear_highlight(p)

## 善灵驻守标记 / 阵法标记
func set_decal(p: Vector2i, kind: String) -> void:
	clear_decal(p)
	var node: Node3D
	if kind == "good":
		node = Sprite3D.new()
		node.texture = Art.good_spirit_texture()
		node.pixel_size = 1.0 / Art.PX_PER_M
		node.position = tile_origin(p) + Vector3(0, 0, 1.2)
		node.modulate = Color(1, 1, 1, 0.9)
		node.material_override = sprite_mat(node.texture)
		node.material_override.render_priority = depth_priority(node.position)
	else:
		var mi := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(5.0, 5.0)
		mi.mesh = plane
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color("b23a2e", 0.5)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = m
		mi.position = tile_origin(p) + Vector3(0, 0.07, 0)
		node = mi
	add_child(node)
	decals[p] = node

func clear_decal(p: Vector2i) -> void:
	if decals.has(p):
		decals[p].queue_free()
		decals.erase(p)
