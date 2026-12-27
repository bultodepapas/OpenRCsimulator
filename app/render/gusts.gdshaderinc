// SC-26: gusts that run over standing crops and tall grass, the waves the Japanese call honami. wind_vec gives their
// strength and gust_travel (shader_clock.gd) the way the air has gone, so a change of wind never makes them jump.
// Every wave repeats in 1,024 m, because gust_travel wraps there. Calm air costs one comparison.
global uniform vec3 wind_vec;
global uniform vec2 gust_travel;

// -1 to 1 at a world point (x, z) in metres. `pixel` is the ground a pixel covers: waves it cannot show fade out.
float gust_wave(vec2 at, float pixel) {
	float speed_squared = dot(wind_vec.xz, wind_vec.xz);
	if (speed_squared < 0.25 || pixel > 30.0) {
		return 0.0;
	}
	vec2 p = (at - gust_travel) * (6.28318530718 / 1024.0);
	// Cat's paws of about 60 m, warped so that no two look alike.
	float bend = sin(5.0 * p.x - 11.0 * p.y);
	float paws = sin(17.0 * p.x + 6.0 * p.y + 2.0 * bend) * sin(15.0 * p.y - 8.0 * p.x + 1.7 * sin(9.0 * p.x + 7.0 * p.y));
	float wave = paws * (1.0 - smoothstep(10.0, 30.0, pixel));
	float fine = 1.0 - smoothstep(0.8, 2.4, pixel);
	if (fine > 0.0) {
		// Ripples of about 7 m inside them, strongest across the wind.
		vec2 way = wind_vec.xz * inversesqrt(speed_squared);
		vec4 across = vec4(way, (way.x + way.y) * 0.7071, (way.x - way.y) * 0.7071);
		vec4 ripples = sin(vec4(149.0 * p.x + 13.0 * p.y, 151.0 * p.y - 11.0 * p.x, 106.0 * (p.x + p.y) + 9.0 * p.y, 104.0 * (p.x - p.y) - 7.0 * p.x) + 2.6 * bend + 3.0 * paws);
		wave = mix(wave, 0.55 * wave + 0.45 * smoothstep(-0.35, 0.5, paws) * dot(across * across, ripples), fine);
	}
	return wave * min(speed_squared / 64.0, 1.0); // in full from a fresh breeze, 8 m/s
}
