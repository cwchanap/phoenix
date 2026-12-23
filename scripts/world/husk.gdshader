shader_type canvas_item;
// A withered crop (HPA-958): its own frame's shading as grey-white straw. A
// modulate only scales channels, so it cannot take the green out of a leaf.

void fragment() {
    float light = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
    COLOR.rgb = vec3(0.3) + light * vec3(0.66, 0.64, 0.6);
}
