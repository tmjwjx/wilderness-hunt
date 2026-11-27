extends SceneTree

const Art = preload("res://scripts/weapon_art.gd")
const SHAPES := {
	&"sling_pair": """
<path fill="none" stroke="#bd8d54" d="M-12 0Q5-14 22-9L17-3 3 0 22 5 22 10Q5 10-12 0"/>
<path fill="#765a45" d="M16-12 25-12 29-8 24-4 17-5 13-8Z M16 3 25 2 30 7 25 12 17 12 13 7Z"/>
<path fill="none" stroke="#e3bf78" stroke-width="1.2" d="M17-9 25-9M17 7 25 6M-5-3-5 3"/>
""",
	&"sling_sharp": """
<path fill="none" stroke="#b78852" d="M-13 0 4-7 25-5 28 4 14 10 3 7Z"/>
<path fill="#6c7570" d="M12-7 21-11 32-4 26 6 16 8 11 2Z"/>
<path fill="#b3b49e" stroke="none" d="M21-11 32-4 21-3 12-7Z"/>
<path fill="none" stroke="#dac18b" stroke-width="1.1" d="M-6-3-8 2M-2-4-5 4M12-1 18 1"/>
""",
	&"sling_ember": """
<path fill="none" stroke="#b87d50" d="M-17 0Q2-18 30-8L32 7Q2 15-17 0Z"/>
<path fill="#654239" d="M11-5 20-10 29-6 33 2 28 9 18 10 10 5Z"/>
<path fill="none" stroke="#ffb45d" stroke-width="2" d="M20-8 19-1 26 0 23 7M19-1 13 3"/>
<path fill="#fff0a1" stroke="none" d="M24 0 27-1 28 2 25 3Z"/>
""",
	&"axe_wide": """
<path fill="none" stroke="#ad8152" stroke-width="4" d="M-24 3-14 0 18 0"/>
<path fill="#80927d" d="M10-4 16-12 28-14Q36-7 35 4L29 11 17 7 10 4Z"/>
<path fill="#afba9a" stroke="none" d="M26-13Q35-5 34 4L29 10 26 9Q31 1 26-13Z"/>
<path fill="none" stroke="#dfb780" stroke-width="1.2" d="M7-3 9 3M10-4 13 4"/>
""",
	&"axe_fast": """
<path fill="none" stroke="#b18150" stroke-width="4" d="M-14 3 12-1"/>
<path fill="#717b71" d="M6-3 11-10 19-11 25-7 21-3 26-1 19 6 9 6Z"/>
<path fill="#c6c5a6" stroke="none" d="M18-10 24-7 20-3 24-1 18 5 16 4 20-1 16-3Z"/>
<path fill="none" stroke="#ead19a" stroke-width="1.2" d="M5-3 7 3M8-4 10 3"/>
""",
	&"axe_twin": """
<path fill="none" stroke="#997552" stroke-width="4" d="M-21 0 20 0"/>
<path fill="#7b5346" d="M-13-4-23-7-32-13-34-5-29 5-20 9-12 4Z M11-3 17-10 29-9 34-2 29 6 20 9 14 5Z"/>
<path fill="none" stroke="#ebc98e" stroke-width="2" d="M-31-10-31-3-27 4M28-7 32-2 28 4"/>
""",
	&"spear_reed": """
<path fill="none" stroke="#966d47" stroke-width="3.4" d="M-34 1 23 0"/>
<path fill="#eae1b2" d="M21-3 36 0 21 4 24 0Z"/>
<path fill="none" stroke="#93ae77" stroke-width="1.5" d="M8-2 10 2M12-2 14 2M16-2 18 2M19-2 20 1"/>
<path fill="#71915e" d="M-15 0-28-7-23 1-15 3Z"/>
""",
	&"spear_fast": """
<path fill="none" stroke="#a1764e" stroke-width="3.8" d="M-20 1 17 0"/>
<path fill="#eed2a1" d="M10-5 19-7 29-3 23 1 16 6 9 4 14 0Z"/>
<path fill="none" stroke="#b77846" stroke-width="1.3" d="M8-3 11 3M11-4 14 2M18-4 23-3"/>
""",
	&"spear_heavy": """
<path fill="none" stroke="#916447" stroke-width="4.6" d="M-30 0 20 0"/>
<path fill="#906d62" d="M12-6 21-9 35 0 21 9 12 6 17 0Z"/>
<path fill="#c49c80" stroke="none" d="M21-9 35 0 25-2 17-4Z"/>
<path fill="none" stroke="#edc88e" stroke-width="1.4" d="M8-3 11 3M12-4 15 4M19-2 24 0 19 2"/>
""",
	&"dart_return": """
<path fill="#dccb9f" d="M-13 8-8-3 6-9 22-8 28-2 17-3 7 0-2 9-11 11Z"/>
<path fill="none" stroke="#9a5d47" stroke-width="1.5" d="M-8 2-4 5M-5-2-1 2M6-5 17-5"/>
""",
	&"dart_cluster": """
<path fill="none" stroke="#aa8157" stroke-width="2.1" d="M-13 0 19-8M-12 1 25 0M-13 3 20 8"/>
<path fill="#e7c89c" d="M12-9 25-10 20-4Z M19-3 32 0 18 4Z M13 6 27 10 14 11Z"/>
<path fill="none" stroke="#dfab74" stroke-width="1.2" d="M-7-4-6 6M-4-3-3 5"/>
""",
	&"dart_feather": """
<path fill="none" stroke="#b99463" stroke-width="2.6" d="M-12 3 24 0"/>
<path fill="#91a681" d="M2 2-8-8-20-8-16-2-7 5Z"/>
<path fill="#f0cf9b" d="M18-3 32 0 18 3 20 0Z"/>
<path fill="none" stroke="#d9dec0" stroke-width="1.2" d="M-15-5-4 1M-9-5-6-2M-13-1-8 2"/>
""",
	&"bramble_root": """
<path fill="#987149" d="M-5-4 0-9 11-12 21-8 26-1 23 8 15 13 3 11-4 5Z"/>
<path fill="none" stroke="#d6b981" stroke-width="1.9" d="M-2-6Q16-5 23 7M2 10Q8-3 20-9M-5 2Q9 5 23-2"/>
<path fill="#8a9a61" d="M9-10 2-14 14-13 17-10Z"/>
<circle cx="18" cy="4" r="3.2" fill="#b96753"/>
""",
	&"bramble_berry": """
<path fill="#a7905b" d="M0 2 6-5 20-8 26-2 23 6 13 10 2 8Z"/>
<path fill="#655447" stroke="none" d="M3 4 12-3 22-5 21 4 12 7Z"/>
<circle cx="7" cy="2" r="3.2" fill="#ba655d"/>
<circle cx="13" cy="0" r="3.6" fill="#9e5067"/>
<circle cx="18" cy="-2" r="3.3" fill="#ba655d"/>
<path fill="#8da06c" d="M22-6 28-12 32-10 27-4Z"/>
""",
	&"bramble_pod": """
<path fill="#6e8050" d="M-3 0 1-6 1-11 7-9 11-14 15-10 22-9 22-5 29-2 25 3 25 8 19 9 14 13 9 10 4 11 1 7Z"/>
<path fill="none" stroke="#c8bc77" stroke-width="1.6" d="M3 0Q11-9 23-2M7 6Q15 1 23 3M12 10 17 6"/>
<path fill="#c8bc77" stroke="none" d="M14-7 18-4 14-2 11-4Z M8 2 12 3 9 7Z"/>
""",
	&"hammer_shove": """
<path fill="none" stroke="#9f704b" stroke-width="5" d="M-25 1 23 0"/>
<path fill="#865342" d="M14-6 22-13 34-9 37-3 34 10 24 13 15 8Z"/>
<path fill="none" stroke="#efa55c" stroke-width="2" d="M23-11 21-3 29 0 25 8M29 0 34-4"/>
<path fill="none" stroke="#d9b681" stroke-width="1.4" d="M9-3 12 3M12-4 15 3"/>
""",
	&"hammer_flat": """
<path fill="none" stroke="#9f7958" stroke-width="5" d="M-29 0 22 0"/>
<path fill="#7c877b" d="M10-4 17-9 33-8 37-4 36 4 30 7 17 8 10 4Z"/>
<path fill="#a6ad95" stroke="none" d="M17-9 33-8 36-5 19-4 12-3Z"/>
<path fill="none" stroke="#d8bd8e" stroke-width="1.4" d="M10-4 13 4M14-5 17 4M30-2 34-2"/>
""",
	&"hammer_ripple": """
<path fill="none" stroke="#957351" stroke-width="5" d="M-23 0 17 0"/>
<path fill="#786b65" d="M12-6 18-12 27-14 34-9 38 0 34 9 27 13 19 12 12 6Z"/>
<path fill="none" stroke="#d6aa73" stroke-width="1.6" d="M21-7 27-9 32-5 33 1 29 6 23 7 19 3 19-1 22-3 26-3 28 0 26 3"/>
<path fill="none" stroke="#e6c78b" stroke-width="1.3" d="M8-4 11 4M12-5 15 4"/>
""",
}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path() or SHAPES.size() != Art.VARIANTS.size():
		printerr("Pass the absolute sprite-sheet PNG path after --.")
		quit(2)
		return
	@warning_ignore("integer_division")
	var size := Art.FRAME * Art.SCALE * Vector2i(Art.COLUMNS, Art.VARIANTS.size() / Art.COLUMNS)
	var sheet := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for id: StringName in Art.VARIANTS:
		var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="78" height="34" viewBox="-39 -17 78 34">
<g stroke="#38251c" stroke-width="1.7" stroke-linejoin="round" stroke-linecap="round" transform="scale(.96)">%s</g></svg>""" % SHAPES[id]
		var sprite := Image.new()
		var error := sprite.load_svg_from_string(svg, Art.SCALE)
		if error != OK or sprite.get_used_rect().size.x < 28:
			printerr("Could not draw equipment variant " + id)
			quit(1)
			return
		sprite.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(sprite, Rect2i(Vector2i.ZERO, sprite.get_size()), Art.frame(id).position)
	quit(0 if sheet.save_png(args[0]) == OK else 1)
