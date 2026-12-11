shader_type canvas_item;
// Red screen-edge vignette used for the damage flash and low-health pulse.

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.75, 0.0, 0.0, 1.0);
// How far in from the edges the red reaches (0 = edges only, 1 = whole screen).
uniform float reach : hint_range(0.0, 1.0) = 0.55;

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float dist = length(centered * vec2(1.0, 0.85));
	float edge = smoothstep(1.0 - reach, 1.35, dist);
	COLOR = vec4(tint.rgb, tint.a * edge * intensity);
}
