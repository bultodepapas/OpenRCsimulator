// Water, dichroic ribbons, acrylic and dragonfly wing cells.
vec4 decoration(vec2 uv, vec2 ratio, inout float metal, inout float gloss) {
	gloss = 0.238;
	float u = uv.x;
	float v = uv.y;
	vec3 c = base_color;
	float a = 0.165;
	if (part == 0 || part == 29) {
		c = mix(vec3(0.006,0.152,0.387), vec3(0.089,0.64,0.712), clamp(v,0.0,1.0));
		if (cut.x < 2.0 || part == 0) {
			vec2 p = fract(uv * ratio * 1.36) - 0.5;
			p.y += 0.1 * sin(14.0 * u);
			float fish = max(disc_mark(p * vec2(0.54,1.0),0.132),
				fill_shape(min(p.x - 0.16 - abs(p.y), 0.34 - p.x)));
			c = mix(c, mix(SUN,SCARLET,stripe(p.x,0.055)), fish);
			c = mix(c, INK, disc_mark(p + vec2(0.126,-0.04),0.027));
			a = mix(0.26,1.0,fish);
			if (fine_detail) {
				float bubble = stripe(length(p - vec2(0.25,0.28))-0.052,0.009);
				a = max(a,bubble);
				c = mix(c,MILK,bubble);
			}
		}
	} else if (part == 30) {
		c = mix(vec3(0.034,0.392,0.105),vec3(0.015,0.163,0.6),smoothstep(0.2,0.86,u));
		vec2 cell = uv * ratio * vec2(3.0,5.0);
		cell.x += 0.34 * sin(cell.y * 2.0);
		vec2 vein = abs(fract(cell)-0.5);
		float line = stripe(min(vein.x,vein.y),fine_detail ? 0.032 : 0.023);
		a = cut.x == 0.0 ? 1.0 : mix(0.26,0.94,line);
		c = mix(c,NAVAL,line);
	} else if (part < 25) {
		float wave = v + 0.22*sin(7.2*u) + 0.065*cos(18.0*u + 3.0*v);
		float d = fract(wave * 1.95);
		c = mix(vec3(0.0,0.61,0.79), vec3(0.9,0.018,0.252), fill_shape(d-0.29));
		c = mix(c,SUN,stripe(d-0.62,0.079));
		a = mix(0.18,1.0,fill_shape(0.71-d));
#ifdef SOLID_SHELL
		// Compact aircraft omit the physical frame. Retain the insert color.
		vec3 insert = vec3(0.51,0.29,0.112);
		if (part == 21) { insert = INK; }
		if (part == 22) { insert = vec3(0.66,0.71,0.76); }
		if (part >= 23) { insert = mix(SUN,NAVAL,smoothstep(0.0,1.0,u)); }
		c = mix(insert,c,a);
#endif
		if (fine_detail) { c = mix(c,MILK,stripe(d-0.515,0.012)); }
	} else {
		float rim = stripe(abs(v-0.5)-0.46,0.012);
		c = mix(vec3(0.58,0.798,0.896),vec3(1.0),rim);
		a += 0.28*rim;
	}
	return vec4(c,a);
}
