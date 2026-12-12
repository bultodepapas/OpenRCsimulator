shader_type spatial;

// The static HX-700 joins several pieces into surfaces whose UVs are all (0,1).
// These mesh-local cut planes lie in gaps between the disconnected components.
uniform int part;
uniform vec3 amber : source_color = vec3(1.0, 0.59, 0.17);
uniform vec3 violet : source_color = vec3(0.65, 0.38, 0.96);
uniform vec3 turquoise : source_color = vec3(0.12, 0.84, 0.79);
uniform vec3 titanium : source_color = vec3(0.67, 0.75, 0.80);
uniform vec3 graphite : source_color = vec3(0.19, 0.24, 0.29);
varying vec3 hardware_color;

void vertex() {
	if (part == 0) {
		// Main rotating ring, driver and head body, from bottom to top.
		hardware_color = VERTEX.y < -0.060 ? amber : (VERTEX.y < -0.033 ? violet : titanium);
	} else if (part == 1) {
		// Tail pitch slider and yoke sit inboard of the rotor hub.
		hardware_color = VERTEX.z < 0.046 ? turquoise : violet;
	} else {
		// Rear, port and starboard servos use matching pitch-link ends.
		hardware_color = VERTEX.x < 0.0 ? amber : (VERTEX.z < 0.0 ? violet : turquoise);
		if (part == 3 && VERTEX.x >= 0.0 && VERTEX.x < 0.016) {
			hardware_color = graphite; // Stationary anti-rotation guide.
		}
	}
}

void fragment() {
	ALBEDO = hardware_color;
	METALLIC = part == 3 ? 0.0 : 0.48;
	ROUGHNESS = part == 3 ? 0.51 : 0.30;
}
