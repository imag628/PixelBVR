class_name AndroidLayout
extends RefCounted

## True for real Android builds, the dev argument "--android-preview", or the
## dedicated Windows preview executable (filename contains "android_preview").
static func is_android_layout() -> bool:
	if OS.has_feature("android") or OS.get_name() == "Android":
		return true
	return is_preview_runtime()


static func is_preview_runtime() -> bool:
	if OS.get_cmdline_user_args().has("--android-preview"):
		return true
	return OS.get_executable_path().get_file().to_lower().contains("android_preview")
