shader_type canvas_item;

// Let the live gallery show through the near-black backing of the square icon.
void fragment() {
	float peak = max(COLOR.r, max(COLOR.g, COLOR.b));
	COLOR.a *= smoothstep(0.23, 0.36, peak);
}
