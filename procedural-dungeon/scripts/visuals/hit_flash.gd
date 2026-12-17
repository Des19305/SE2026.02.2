class_name HitFlash
extends RefCounted
## Pure white flash for a sprite that was just hit. A modulate above 1.0 only
## brightens the sprite's own colours, so the flash needs a shader to be white.

## How long a hit enemy stays white (seconds).
const DURATION: float = 0.08

const SHADER_CODE := """
shader_type canvas_item;
uniform float flash : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	vec4 base = texture(TEXTURE, UV) * COLOR;
	COLOR = vec4(mix(base.rgb, vec3(1.0), flash), base.a);
}
"""

static var _shader: Shader = null


## A new material per sprite, one shared shader.
static func make_material() -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	var material := ShaderMaterial.new()
	material.shader = _shader
	return material
