extends RefCounted
## Physical wings of the long court. The central repair yard stays at its
## original elevation and size. All new runs climb 1 in 4 or less.
const SIDES := [-1.0, 1.0]
const COVERS := [
	# x, z, yaw, height. Offset the approach to leave a lane to the charge mage.
	Vector4(-5.8, 35.4, -0.38, 1.55), Vector4(10.8, 31.2, 0.42, 1.95),
	Vector4(-12.1, 27.4, -0.8, 2.4), Vector4(3.65, 24.9, 0.19, 1.28),
	Vector4(15.8, 21.5, 0.78, 1.55), Vector4(-4.2, 19.8, 0.17, 1.76),
	# Split the final court around the concentric dial.
	Vector4(-7.3, -23.3, -0.62, 1.65), Vector4(5.4, -25.6, 0.64, 2.1),
	Vector4(-12.4, -32.9, 0.78, 1.88), Vector4(13.2, -31.2, -0.55, 1.55),
	Vector4(-5.6, -38.7, 0.36, 1.3), Vector4(8.4, -37.8, -0.48, 1.65),
]

var _stone: Material
var _trim: Material
var _dark: Material
var _court: Node3D


func build(realm: Node3D, stone: Material, trim: Material, dark: Material) -> void:
	_court = Node3D.new()
	_court.name = "LongCourt"
	realm.add_child(_court)
	_stone = stone
	_trim = trim
	_dark = dark
	for side: float in SIDES:
		# West gallery overlooks the approach, east gallery overlooks the clock.
		_gallery(side, -side * 22.0)
		_gallery(side, side * 21.0, 1.25)
		for line: float in SlothRealm.YARD_LINES:
			_pier(Vector3(side * 11.8, 0, line), 8.6)
		for z: float in [-43, -27, -7, 8, 30, 44]:
			_pier(Vector3(side * 29.4, 0, z), 10.3 if absf(z) > 35 else 7.4)
		_pier(Vector3(side * 15.6, 0, 39.4), 6.8)
		_pier(Vector3(side * 16.3, 0, -40.8), 8.6)
		_cover(Vector3(side * 23, 0, 0), side * 0.46, 2.1)
	for item: Vector4 in COVERS:
		_cover(Vector3(item.x, 0, item.y), item.z, item.w)


func _pier(at: Vector3, height: float) -> void:
	var pier := SlothRealm.box(_court, at + Vector3.UP * height * 0.5, Vector3(2.6, height, 2.6), _stone, true)
	pier.add_to_group("sloth_gallery_pier")
	SlothRealm.box(pier, Vector3.UP * (height * 0.5 + 0.19), Vector3(3.5, 0.38, 3.5), _stone, false)
	SlothRealm.box(pier, Vector3.UP * (height * 0.5 - 0.17), Vector3(2.94, 0.23, 2.94), _trim, false)


func _cover(at: Vector3, yaw: float, height: float) -> void:
	var cover := SlothRealm.box(_court, at + Vector3.UP * height * 0.5, Vector3(3.8, height, 1.52), _stone, true)
	cover.add_to_group("sloth_vault_screen")
	cover.rotation.y = yaw
	SlothRealm.box(cover, Vector3.UP * (height * 0.5), Vector3(3.88, 0.085, 1.59), _trim, false)
	SlothRealm.box(cover, Vector3.DOWN * (height * 0.5 - 0.16), Vector3(3.83, 0.21, 1.56), _dark, false)


func _gallery(side: float, z: float, rise := 2.25) -> void:
	var center := Vector3(side * 22.6, 0, z)
	var deck := SlothRealm.box(_court, center + Vector3.UP * rise * 0.5, Vector3(7, rise, 13), _stone, true)
	deck.name = "FlankGallery"
	for line: float in SlothRealm.YARD_LINES:
		if absf(line - z) < 6.5:
			SlothRealm.box(deck, Vector3(0, rise * 0.5 + 0.014, line - z), Vector3(7, 0.025, 0.34), _trim, false)
	_cover(center + Vector3(side * 1.15, rise, 0), side * 0.24, 1.37)
	var run := rise * 4
	for end: float in SIDES:
		var angle := end * atan2(rise, run)
		var top := center + Vector3(0, rise * 0.5, end * (6.5 + run * 0.5))
		var ramp := SlothRealm.box(_court, top - Basis(Vector3.RIGHT, angle).y * 0.22,
			Vector3(6.2, 0.44, Vector2(run, rise).length()), _stone, true)
		ramp.name = "GalleryRamp"
		ramp.rotation.x = angle
		for edge: float in SIDES:
			SlothRealm.box(ramp, Vector3(edge * 2.94, 0.226, 0), Vector3(0.12, 0.015, Vector2(run, rise).length()), _trim, false)
	var tag := ("WestGallery" if side < 0.0 else "EastGallery") + ("North" if z < 0.0 else "South")
	var link_z := z - (1.8 if (side > 0.0 and z > 0.0) else 0.0)
	GroundLocomotion3D.add_elevation_link_pair(
		_court,
		tag,
		Vector3(side * 20.3, rise, link_z),
		Vector3(side * 17.2, 0.0, link_z),
		true
	)
