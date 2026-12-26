class_name GamePaths
extends RefCounted

## Portable player-editable file locations.
## Exported game: files live beside PixelBVR.exe (the game directory).
## Editor/dev runs: files live in the project root so we never write beside the
## Godot editor executable. Automated tests may set base_dir_override before
## loading configs/settings.

const CONFIG_DIR_NAME := "config"
const KEYBINDINGS_FILE_NAME := "keybindings.cfg"

static var base_dir_override: String = ""


static func game_dir() -> String:
	if not base_dir_override.is_empty():
		return base_dir_override.simplify_path()
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://").simplify_path()
	return OS.get_executable_path().get_base_dir().simplify_path()


static func user_config_dir() -> String:
	return game_dir().path_join(CONFIG_DIR_NAME)


static func keybindings_path() -> String:
	return game_dir().path_join(KEYBINDINGS_FILE_NAME)
