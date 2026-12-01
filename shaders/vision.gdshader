// Line-of-sight fog of war (Project Zomboid style).
// A full-screen quad: every pixel's world position is rebuilt from the depth buffer, then
// darkened if it is outside the player's view cone, beyond view range, or behind an obstacle.
// Obstacles come from `vis_tex`: one texel per direction around the player holding how far
// a ray got before hitting a wall (written every frame by main.gd).
shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, blend_mix;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D vis_tex : repeat_enable, filter_linear;

uniform vec3 player_pos;
uniform float facing = 0.0;          // radians, same convention as atan2(x, z)
uniform float half_fov = 1.66;       // ~190 degree cone: only what is behind you is hidden
uniform float near_radius = 3.5;     // always aware of what's right around you
uniform float max_dist = 36.0;       // distance encoded as 1.0 in vis_tex
uniform float view_dist = 34.0;      // how far you can see right now (short at night)
uniform float torch_on = 0.0;
uniform float torch_half = 0.32;
uniform float torch_dist = 18.0;
uniform float strength = 0.72;
uniform vec3 fog_color = vec3(0.015, 0.02, 0.035);
uniform float compat = 0.0;          // 1.0 when running on the Compatibility (OpenGL) renderer
uniform int debug_view = 0;          // 1 = world position, 2 = sight distance (development only)

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	// Forward+/Mobile store depth 0..1 (reversed); the Compatibility renderer uses -1..1.
	vec3 ndc = compat > 0.5 ? vec3(SCREEN_UV, depth) * 2.0 - 1.0 : vec3(SCREEN_UV * 2.0 - 1.0, depth);
	vec4 world = INV_VIEW_MATRIX * INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	world.xyz /= world.w;

	vec2 d = world.xz - player_pos.xz;
	float dist = length(d);
	float ang = atan(d.x, d.y);
	float u = fract(ang / (2.0 * PI) + 1.0);
	float wall = texture(vis_tex, vec2(u, 0.5)).r * max_dist;

	// Behind an obstacle (a little margin so the obstacle's own face stays visible)
	float occluded = smoothstep(wall + 0.35, wall + 1.4, dist);
	// Outside the view cone
	float da = abs(mod(ang - facing + PI, 2.0 * PI) - PI);
	float cone = smoothstep(half_fov - 0.3, half_fov + 0.3, da);    // soft edge, like peripheral vision
	// Beyond view range; the flashlight beam reaches further at night
	float range = view_dist;
	if (torch_on > 0.5 && da < torch_half) {
		range = max(range, torch_dist);
	}
	float far = smoothstep(range - 3.0, range, dist);
	// Peripheral awareness: right around you the cone doesn't apply (walls still do)
	float near = 1.0 - smoothstep(near_radius - 0.6, near_radius + 0.6, dist);

	float fog = max(occluded, max(far, cone) * (1.0 - near));
	ALBEDO = fog_color;
	ALPHA = fog * strength;
	if (debug_view == 1) {
		ALBEDO = vec3(fract(world.x * 0.25), fract(world.z * 0.25), clamp(dist / 40.0, 0.0, 1.0));
		ALPHA = 1.0;
	} else if (debug_view == 2) {
		ALBEDO = vec3(wall / max_dist, occluded, cone);
		ALPHA = 1.0;
	}
}
