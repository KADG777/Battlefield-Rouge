class_name SchoolBadge
extends PanelContainer
## Silhouette plus the direction words for one school.
## Vertical slices call setup(). Styled in V3 honed matte obsidian carved crystal.

const PLATE := Color(0.036, 0.041, 0.052, 0.92)
const TEXT := Color("e5e2da")

var school: School


func setup(shown: School, icon_size: int = 48) -> void:
	school = shown
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var muted_accent := school.accent.lerp(CrystalStyle.MUTED_SLATE_LIP, 0.22)
	CrystalStyle.attach_crystal_slab(self, {
		"cuts": Vector4(10.0, 4.0, 10.0, 4.0),
		"bevel_width": 4.5,
		"shadow_pad": 12.0,
		"accent": muted_accent,
		"accent_inlay_width": 2.5,
		"inner_groove_alpha": 0.30,
		"pad_left": 14.0,
		"pad_right": 14.0,
		"pad_top": 8.0,
		"pad_bottom": 8.0,
	})

	var row := HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	add_child(row)

	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = school.icon
	icon.custom_minimum_size = Vector2(icon_size, icon_size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = CrystalStyle.TEXT_PRIMARY
	row.add_child(icon)

	var text := VBoxContainer.new()
	text.name = "Text"
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_constant_override("separation", 1)
	row.add_child(text)

	var title := CrystalStyle.make_etched_label(school.title, 20, muted_accent.lerp(TEXT, 0.35), 700)
	title.name = "Title"
	text.add_child(title)

	var direction := CrystalStyle.make_etched_label(school.direction, 14, CrystalStyle.TEXT_SECONDARY, 500)
	direction.name = "Direction"
	text.add_child(direction)
