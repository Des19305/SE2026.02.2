extends Node
## Centralized runtime localization service (Autoload: L10n).
## Supports exactly two locales: "vi" (Tiếng Việt, default) and "en" (English).
## Persists language preference in user://settings.cfg under [general] language.

signal locale_changed(new_locale: String)

const TranslationsScript := preload("res://scripts/localization/translations.gd")
const DEFAULT_SETTINGS_PATH := "user://settings.cfg"
const SECTION_GENERAL := "general"
const KEY_LANGUAGE := "language"
const LOCALE_VI := "vi"
const LOCALE_EN := "en"
const DEFAULT_LOCALE := LOCALE_VI
const SUPPORTED_LOCALES := [LOCALE_VI, LOCALE_EN]

static var _current_locale: String = DEFAULT_LOCALE
static var _instance: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_instance = self
	if DisplayServer.get_name() != "headless":
		var persisted := read_persisted_locale(DEFAULT_SETTINGS_PATH)
		set_locale(persisted, false)
	else:
		TranslationServer.set_locale(_current_locale)


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


static func normalize_locale(locale: String) -> String:
	var cleaned := locale.strip_edges().to_lower()
	if cleaned.begins_with("en"):
		return LOCALE_EN
	return LOCALE_VI


static func get_locale() -> String:
	return _current_locale


static func get_locale_display_name(locale: String = "") -> String:
	var target := _current_locale if locale.is_empty() else normalize_locale(locale)
	return "English" if target == LOCALE_EN else "Tiếng Việt"


static func set_locale(
	locale: String,
	persist: bool = true,
	settings_path: String = DEFAULT_SETTINGS_PATH
) -> String:
	var normalized := normalize_locale(locale)
	var changed := _current_locale != normalized
	_current_locale = normalized
	TranslationServer.set_locale(_current_locale)
	if persist and not settings_path.is_empty():
		save_persisted_locale(_current_locale, settings_path)
	if changed and _instance != null and is_instance_valid(_instance):
		_instance.locale_changed.emit(_current_locale)
	return _current_locale


static func toggle_locale(
	persist: bool = true,
	settings_path: String = DEFAULT_SETTINGS_PATH
) -> String:
	var next_locale := LOCALE_EN if _current_locale == LOCALE_VI else LOCALE_VI
	return set_locale(next_locale, persist, settings_path)


static func read_persisted_locale(path: String = DEFAULT_SETTINGS_PATH) -> String:
	if path.is_empty() or not FileAccess.file_exists(path):
		return DEFAULT_LOCALE
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return DEFAULT_LOCALE
	return normalize_locale(str(config.get_value(SECTION_GENERAL, KEY_LANGUAGE, DEFAULT_LOCALE)))


static func save_persisted_locale(locale: String, path: String = DEFAULT_SETTINGS_PATH) -> Error:
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var base_dir := path.get_base_dir()
	if not base_dir.is_empty() and base_dir != "user:":
		DirAccess.make_dir_recursive_absolute(base_dir)
	var config := ConfigFile.new()
	if FileAccess.file_exists(path):
		config.load(path)
	config.set_value(SECTION_GENERAL, KEY_LANGUAGE, normalize_locale(locale))
	return config.save(path)


static func connect_locale_changed(callable: Callable) -> void:
	if _instance != null and is_instance_valid(_instance):
		if not _instance.locale_changed.is_connected(callable):
			_instance.locale_changed.connect(callable)


static func disconnect_locale_changed(callable: Callable) -> void:
	if _instance != null and is_instance_valid(_instance):
		if _instance.locale_changed.is_connected(callable):
			_instance.locale_changed.disconnect(callable)


static func t(key: String, args: Array = []) -> String:
	var table: Dictionary = TranslationsScript.CATALOG.get(_current_locale, TranslationsScript.CATALOG[DEFAULT_LOCALE])
	var template: String = ""
	if table.has(key):
		template = str(table[key])
	elif TranslationsScript.CATALOG[DEFAULT_LOCALE].has(key):
		push_warning("L10n: missing key '%s' in locale '%s'" % [key, _current_locale])
		template = str(TranslationsScript.CATALOG[DEFAULT_LOCALE][key])
	else:
		push_warning("L10n: unknown translation key '%s'" % key)
		return key
	if args.is_empty():
		return template
	return template % args
