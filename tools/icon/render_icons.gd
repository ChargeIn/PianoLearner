# Renders the icon SVGs in res://assets/icon/ to the PNGs the Android export uses.
# Run through tools/icon/generate_icon.py, or directly:
#   godot --headless --path godot --script tools/icon/render_icons.gd
extends SceneTree

const ICON_DIR = "res://assets/icon/"

func _init() -> void:
	_render("icon.svg", "icon_192.png", 192)
	for layer in ["foreground", "background", "monochrome"]:
		_render("icon_%s.svg" % layer, "icon_%s_432.png" % layer, 432)
	quit()

func _render(source: String, target: String, size: int) -> void:
	var image := Image.new()
	var err := image.load_svg_from_string(FileAccess.get_file_as_string(ICON_DIR + source), size / 432.0)
	if err != OK:
		printerr("could not render ", source, ": ", error_string(err))
		return
	image.save_png(ICON_DIR + target)
	print("rendered ", target)
