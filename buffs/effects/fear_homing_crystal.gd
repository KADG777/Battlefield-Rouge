class_name FearHomingCrystal
extends Node
## Steering attached to the reflected production Projectile. Its swept collision,
## source ownership, parry exclusion and world occlusion remain authoritative.

var projectile: Projectile
var target: Node3D
var target_position: Callable
var impact_callback: Callable


func _ready() -> void:
	process_physics_priority = -5
	projectile = get_parent() as Projectile
	if projectile != null and projectile.has_signal("impacted"):
		projectile.connect("impacted", _on_impact)
	if projectile != null:
		var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
		var crystal_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_CRYSTAL_PROJ, {
			"obsidian_color": Color(0.025, 0.008, 0.048, 1.0),
			"vein_color": PanicFlawStatus.COLOR,
			"rim_color": Color(0.94, 0.80, 1.0, 1.0),
			"vein_scale": 7.0,
			"vein_width": 0.36,
			"emission_strength": 3.0 if not is_prism else 4.0,
			"roughness_val": 0.10,
		})
		var replaced_mesh := false
		for node in projectile.get_children():
			if node is MeshInstance3D:
				if not replaced_mesh:
					node.mesh = BoonVfxStyle.faceted_crystal_mesh(0.11, 0.62, 6, false, 0.28)
					node.material_override = crystal_mat
					node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					replaced_mesh = true
				else:
					node.visible = false
			elif node is OmniLight3D:
				node.light_color = PanicFlawStatus.COLOR
			elif node is Sprite3D:
				node.visible = false
		var wake := BoonVfxStyle.build_wake_ribbon(1.15, 0.18, PanicFlawStatus.COLOR, 2.6 if not is_prism else 3.5)
		wake.position = Vector3(0.0, 0.0, 0.14)
		projectile.add_child(wake)


func _physics_process(_delta: float) -> void:
	if get_tree().paused or not is_instance_valid(projectile) or not is_instance_valid(target):
		return
	var point: Vector3 = target_position.call() if target_position.is_valid() else target.global_position + Vector3.UP
	var direction := point - projectile.global_position
	if direction.length_squared() > 0.00001:
		projectile.look_at(point, Vector3.UP if absf(direction.normalized().y) < 0.99 else Vector3.FORWARD)


func _on_impact(victim: Node, point: Vector3) -> void:
	if is_instance_valid(victim) and impact_callback.is_valid():
		impact_callback.call(victim, point)
	impact_callback = Callable()
