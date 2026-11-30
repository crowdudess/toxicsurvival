// Full-screen post-process: pixel snap, desaturation, zone tint, posterize, vignette.
// It gives the grey-box (and later, mixed free asset packs) one consistent look.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float pixel_size = 2.0;
uniform float levels = 7.0;
uniform float desaturate = 0.4;
uniform vec3 tint = vec3(1.0);
uniform float vignette = 0.45;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * pixel_size;
	vec2 uv = floor(SCREEN_UV / px) * px + px * 0.5;
	vec3 c = textureLod(screen_tex, uv, 0.0).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(g), desaturate);
	c *= tint;
	c = floor(c * levels + 0.5) / levels;
	vec2 d = SCREEN_UV - 0.5;
	c *= 1.0 - dot(d, d) * vignette * 2.0;
	COLOR = vec4(c, 1.0);
}
