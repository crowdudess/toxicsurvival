// Full-screen post-process: pixel snap, desaturation, zone tint, brightness, posterize, vignette.
// It gives the grey-box (and later, mixed free asset packs) one consistent look.
// `strength` 0 = untouched image (F2 in game), `brightness` is adjustable with [ and ].
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float pixel_size = 1.5;
uniform float levels = 14.0;
uniform float desaturate = 0.3;
uniform vec3 tint = vec3(1.0);
uniform float brightness = 1.15;
uniform float lift = 0.035;          // raises the blacks so shadows never crush to pure black
uniform float vignette = 0.22;
uniform float strength = 1.0;

void fragment() {
	vec3 orig = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;

	vec2 px = SCREEN_PIXEL_SIZE * pixel_size;
	vec2 uv = floor(SCREEN_UV / px) * px + px * 0.5;
	vec3 c = textureLod(screen_tex, uv, 0.0).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(g), desaturate);
	c *= tint * brightness;
	c = c * (1.0 - lift) + lift;
	c = floor(c * levels + 0.5) / levels;
	vec2 d = SCREEN_UV - 0.5;
	c *= 1.0 - dot(d, d) * vignette * 2.0;

	COLOR = vec4(mix(orig * brightness, c, strength), 1.0);
}
