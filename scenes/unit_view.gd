extends Node3D
class_name UnitView
## 单位视图：Sprite3D 贴片 + 头顶血条 + 简单动效。
## 逻辑状态已由 GameState 持有，这里只负责"长得像"和"动"。

var sprite: Sprite3D
var hp_bar: Sprite3D
var tile := Vector2i(-1, -1)

func _init() -> void:
	sprite = Sprite3D.new()
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.pixel_size = 1.0 / Art.PX_PER_M
	sprite.material_override = BoardView.sprite_mat(null)
	add_child(sprite)
	hp_bar = Sprite3D.new()
	hp_bar.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	hp_bar.pixel_size = 1.0 / Art.PX_PER_M
	hp_bar.material_override = BoardView.sprite_mat(null)
	add_child(hp_bar)

## 位置变化后同步渲染序：画家算法，地面深度大者后画（压前者）
func apply_depth() -> void:
	var p := depth_priority()
	sprite.material_override.render_priority = p
	hp_bar.material_override.render_priority = p

func depth_priority() -> int:
	return BoardView.depth_priority(position)

func _set_sprite(tex: Texture2D) -> void:
	sprite.texture = tex
	sprite.material_override.albedo_texture = tex  # material_override 会盖掉自带贴图
	# 贴图底部对齐到节点原点（脚站在地面上）
	sprite.offset.y = tex.get_height() / 2.0

func as_ghost(g: Ghost) -> void:
	_set_sprite(Art.ghost_texture(g.clan, g.tier))
	hp_bar.visible = true
	hp_bar.position.y = sprite.texture.get_height() / Art.PX_PER_M + 0.25
	set_hp(g.hp, g.max_hp(), Art.ZHU if g.clan == Defs.Clan.GUI else Color("8fae6a"))

func as_disciple(d: Disciple) -> void:
	_set_sprite(Art.disciple_texture(d.school))
	hp_bar.visible = false  # 弟子无血量

func set_hp(hp: int, max_hp: int, c: Color) -> void:
	hp_bar.texture = Art.hp_bar_texture(float(hp) / max(1, max_hp), c)
	hp_bar.material_override.albedo_texture = hp_bar.texture

## 跳格移动（表现层自己的 tween，逻辑早已落位）
func hop_to(world_pos: Vector3, dur: float = 0.28) -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "position:x", world_pos.x, dur)
	tw.tween_property(self, "position:z", world_pos.z, dur)
	tw.chain().tween_property(self, "position:y", 0.0, dur * 0.5).from(1.1)

func flash(c: Color) -> void:
	sprite.modulate = c
	var tw := create_tween()
	tw.tween_interval(0.12)
	tw.tween_callback(func(): sprite.modulate = Color.WHITE)

func bump_up(scale: float = 1.18) -> void:
	var tw := create_tween()
	tw.tween_property(sprite, "scale", Vector3.ONE * scale, 0.12)
	tw.tween_property(sprite, "scale", Vector3.ONE, 0.18)

func fade_out() -> void:
	var tw := create_tween()
	tw.tween_property(sprite, "modulate:a", 0.0, 0.4)

func dispose() -> void:
	var tw := create_tween()
	tw.tween_property(sprite, "modulate:a", 0.0, 0.35)
	tw.tween_callback(queue_free)
