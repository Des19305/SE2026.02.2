class_name PixelUITheme
extends RefCounted
## Centralized Classic Fantasy RPG visual tokens and pixel-art style helpers (Issue #129).
##
## Visual palette is tuned to harmonize with 0x72's 16x16 DungeonTileset II v1.7 (warm
## tavern oak, dark leather/slate, burnished bronze/gold frames, and parchment text).
## All StyleBoxes use zero corner radius and anti_aliasing = false for crisp pixel edges.
##
## Typography uses the owner-approved VT323 pixel font (SIL Open Font License 1.1)
## imported with antialiasing = NONE, subpixel_positioning = DISABLED, and
## allow_system_fallback = false so no silent hybrid/non-pixel substitution can occur.

const THEME_PATH := "res://assets/ui/pixel_ui_theme.tres"
const APPROVED_FONT_PATH := "res://assets/fonts/VT323-Regular.ttf"
const APPROVED_FONT_LICENSE_PATH := "res://assets/fonts/OFL.txt"
const DEFAULT_FONT_SIZE := 20

# --- Classic Fantasy RPG Color Tokens ---
const COLOR_BACKDROP_DARK := Color(0.09, 0.065, 0.055, 1.0)
const COLOR_MODAL_DIMMER := Color(0.05, 0.035, 0.03, 0.25)

const COLOR_PANEL_BG := Color(0.16, 0.12, 0.10, 0.50)
const COLOR_PANEL_HUD_BG := Color(0.14, 0.105, 0.09, 0.32)
const COLOR_PANEL_INSET_BG := Color(0.10, 0.075, 0.065, 0.70)
const COLOR_TOOLTIP_BG := Color(0.12, 0.09, 0.075, 0.55)

const COLOR_BORDER_BRONZE := Color(0.72, 0.53, 0.26, 1.0)
const COLOR_BORDER_GOLD := Color(0.95, 0.78, 0.34, 1.0)
const COLOR_BORDER_BAG := Color(0.62, 0.53, 0.40, 1.0)
const COLOR_BORDER_DARK := Color(0.32, 0.24, 0.17, 1.0)
const COLOR_PIXEL_SHADOW := Color(0.05, 0.035, 0.03, 0.65)

const COLOR_BTN_NORMAL_BG := Color(0.24, 0.175, 0.135, 0.72)
const COLOR_BTN_HOVER_BG := Color(0.35, 0.255, 0.185, 0.82)
const COLOR_BTN_PRESSED_BG := Color(0.15, 0.105, 0.085, 0.78)
const COLOR_BTN_DISABLED_BG := Color(0.15, 0.14, 0.135, 0.58)
const COLOR_BTN_DISABLED_BORDER := Color(0.32, 0.29, 0.27, 1.0)

const COLOR_SLOT_NORMAL_BG := Color(0.19, 0.14, 0.11, 0.68)
const COLOR_SLOT_HOVER_BG := Color(0.29, 0.21, 0.155, 0.80)
const COLOR_SLOT_PRESSED_BG := Color(0.13, 0.095, 0.075, 0.75)

const COLOR_TEXT_PRIMARY := Color(0.96, 0.92, 0.82, 1.0)
const COLOR_TEXT_HOVER := Color(1.0, 0.97, 0.86, 1.0)
const COLOR_TEXT_PRESSED := Color(0.98, 0.85, 0.44, 1.0)
const COLOR_TEXT_TITLE := Color(0.98, 0.84, 0.38, 1.0)
const COLOR_TEXT_SUBTLE := Color(0.78, 0.70, 0.56, 1.0)
const COLOR_TEXT_DISABLED := Color(0.50, 0.46, 0.42, 1.0)
const COLOR_TEXT_OUTLINE := Color(0.07, 0.05, 0.04, 0.95)

const COLOR_VICTORY := Color(0.42, 0.88, 0.52, 1.0)
const COLOR_DANGER := Color(0.94, 0.38, 0.36, 1.0)
const COLOR_BOON := Color(0.58, 0.90, 0.68, 1.0)
const COLOR_COIN_GOLD := Color(0.98, 0.84, 0.34, 1.0)

# --- Vietnamese Glyph Coverage Reference Sets ---
const VIETNAMESE_ALPHABET_LOWER := "aăâbcdđeêghiklmnoôơpqrstuưvxy"
const VIETNAMESE_ALPHABET_UPPER := "AĂÂBCDĐEÊGHIKLMNOÔƠPQRSTUƯVXY"
const VIETNAMESE_SPECIAL_LOWER := "ăâêôơưđ"
const VIETNAMESE_SPECIAL_UPPER := "ĂÂÊÔƠƯĐ"
const VIETNAMESE_TONES_LOWER := (
	"áàảãạ"
	+ "ắằẳẵặ"
	+ "ấầẩẫậ"
	+ "éèẻẽẹ"
	+ "ếềểễệ"
	+ "íìỉĩị"
	+ "óòỏõọ"
	+ "ốồổỗộ"
	+ "ớờởỡợ"
	+ "úùủũụ"
	+ "ứừửữự"
	+ "ýỳỷỹỵ"
)
const VIETNAMESE_TONES_UPPER := (
	"ÁÀẢÃẠ"
	+ "ẮẰẲẴẶ"
	+ "ẤẦẨẪẬ"
	+ "ÉÈẺẼẸ"
	+ "ẾỀỂỄỆ"
	+ "ÍÌỈĨỊ"
	+ "ÓÒỎÕỌ"
	+ "ỐỒỔỖỘ"
	+ "ỚỜỞỠỢ"
	+ "ÚÙỦŨỤ"
	+ "ỨỪỬỮỰ"
	+ "ÝỲỶỸỴ"
)
const VIETNAMESE_REPRESENTATIVE_SENTENCE := (
	"Bắt đầu hành trình khám phá hầm ngục cổ điển: "
	+ "Nhập mã khởi tạo hoặc để trống để thử thách ngẫu nhiên!"
)
const VIETNAMESE_VERIFICATION_SAMPLE := (
	VIETNAMESE_ALPHABET_LOWER + " "
	+ VIETNAMESE_ALPHABET_UPPER + " "
	+ VIETNAMESE_TONES_LOWER + " "
	+ VIETNAMESE_TONES_UPPER + " "
	+ VIETNAMESE_REPRESENTATIVE_SENTENCE
)


static func load_shared_theme() -> Theme:
	if ResourceLoader.exists(THEME_PATH):
		var loaded: Variant = load(THEME_PATH)
		if loaded is Theme:
			var theme_res := loaded as Theme
			_try_apply_approved_font(theme_res)
			return theme_res
	return null


static func load_approved_pixel_font() -> FontFile:
	if not has_approved_pixel_font():
		return null
	var loaded_font: Variant = load(APPROVED_FONT_PATH)
	if loaded_font is FontFile:
		var font_file := loaded_font as FontFile
		font_file.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		font_file.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		font_file.hinting = TextServer.HINTING_NONE
		font_file.allow_system_fallback = false
		return font_file
	return null


static func make_pixel_bar_fill(fill_color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill_color
	box.anti_aliasing = false
	box.set_corner_radius_all(0)
	return box


static func has_approved_pixel_font() -> bool:
	return not APPROVED_FONT_PATH.is_empty() and ResourceLoader.exists(APPROVED_FONT_PATH)


## Checks every non-whitespace character in [param sample] directly against [param font]'s
## own glyph table (with system fallback disabled) and TextServer glyph indices.
static func verify_vietnamese_glyph_coverage(
	font: FontFile = null,
	sample: String = VIETNAMESE_VERIFICATION_SAMPLE,
	font_size: int = DEFAULT_FONT_SIZE
) -> Dictionary:
	var target_font := font if font != null else load_approved_pixel_font()
	if target_font == null:
		return {
			"ok": false,
			"checked_count": 0,
			"missing": ["<font_unavailable>"],
			"zero_glyph": [],
		}
	target_font.allow_system_fallback = false
	var ts := TextServerManager.get_primary_interface()
	var rids := target_font.get_rids()
	var font_rid: RID = rids[0] if not rids.is_empty() else RID()

	var missing: Array[String] = []
	var zero_glyph: Array[String] = []
	var checked := 0
	for i in range(sample.length()):
		var ch := sample.substr(i, 1)
		if ch.strip_edges().is_empty():
			continue
		checked += 1
		var code := ch.unicode_at(0)
		if not target_font.has_char(code):
			var label := "%s (U+%04X)" % [ch, code]
			if not missing.has(label):
				missing.append(label)
		elif font_rid.is_valid() and ts.font_get_glyph_index(font_rid, font_size, code, 0) == 0:
			var z_label := "%s (U+%04X)" % [ch, code]
			if not zero_glyph.has(z_label):
				zero_glyph.append(z_label)
	return {
		"ok": missing.is_empty() and zero_glyph.is_empty() and checked > 0,
		"checked_count": checked,
		"missing": missing,
		"zero_glyph": zero_glyph,
	}


static func _try_apply_approved_font(theme_res: Theme) -> void:
	if theme_res == null:
		return
	var font_file := load_approved_pixel_font()
	if font_file != null:
		theme_res.default_font = font_file
		if theme_res.default_font_size <= 0:
			theme_res.default_font_size = DEFAULT_FONT_SIZE
