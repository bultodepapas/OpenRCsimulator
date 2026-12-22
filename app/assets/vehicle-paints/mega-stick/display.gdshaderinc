// Generic display-team insignia and original courier markings.
vec4 decoration(vec2 uv, vec2 ratio, inout float metal, inout float gloss) {
	float u = uv.x;
	float v = uv.y;
	bool body = cut.x == 0.0;
	float sweep = u + (body ? 0.08 : 0.38) * (v - 0.5);
	vec3 c = base_color;
	float a = 1.0;
	if (part == 31) {
		vec2 p = fract(uv * ratio * 1.5) - 0.5;
		float r = length(p);
		c = mix(c, SUN, stripe(r-0.25,0.143));
		c = mix(c, vec3(0.94,0.093,0.295), stripe(r-0.258+0.023*sin(p.x*29.0),0.102));
		if (fine_detail) {
			float sprinkle = stripe(fract((p.x+p.y)*7.0)-0.5,0.102)*stripe(r-0.25,0.037);
			c = mix(c,MILK,sprinkle);
		}
	} else if (part <= 34) {
		float line = body ? v-0.37 : sweep-0.83;
		c = mix(c,part == 34 ? INK : SCARLET,stripe(line,0.092));
		if (body) {
			vec2 port = vec2(fract(u*13.0)-0.5,(v-0.62)*1.34);
			c = mix(c,MILK,disc_mark(port,0.179));
			c = mix(c,NAVAL,disc_mark(port,0.137));
			c = mix(c,NAVAL,disc_mark((uv-vec2(0.148,0.81))*vec2(2.1,1.0),0.21));
		}
		if (part == 32) {
			vec2 p = (uv-vec2(0.65,0.55))*ratio;
			c = mix(c,SCARLET,disc_mark(p,0.255));
			c = mix(c,MILK,star_mark(p,0.219));
		}
	} else if (part == 35) {
		vec2 p = abs((uv-vec2(0.52,0.5))*ratio);
		c = mix(SCARLET,MILK,max(stripe(sweep-0.81,0.056),fill_shape(min(0.29-max(p.x,p.y),0.088-min(p.x,p.y)))));
	} else if (part == 36) {
		float arc = v-0.28-0.47*u*u;
		c = mix(NAVAL,SUN,stripe(arc,0.089));
		if (fine_detail) { c = mix(c,SUN,stripe(arc+0.134,0.012)); }
	} else if (part == 37) {
		c = mix(c,NAVAL,stripe(sweep-0.79,0.064));
		c = mix(c,SCARLET,fill_shape(sweep-0.895));
		c = mix(c,NAVAL,fill_shape(0.27-abs(v-0.69)-0.43*u));
	} else {
		vec2 q = uv * ratio;
		if (part >= 42) { q = floor(q*13.0)/13.0; }
		float wave = sin(q.x*8.0+q.y*4.0)+cos(q.y*11.0-q.x*3.4);
		float patch = fill_shape(wave-0.37);
		c *= 0.82+0.18*sin(q.x*15.0);
		c = mix(c,part == 43 ? vec3(0.157,0.233,0.29) : vec3(0.239,0.122,0.046),patch);
		if (part >= 40) { a = mix(0.43,1.0,patch); }
		float belly = body ? fill_shape((part == 40 ? 0.16 : 0.238)-v) : fill_shape(underside-0.35);
		c = mix(c,vec3(0.44,0.489,0.51),belly);
		a = max(a,belly);
		if (body) {
			float jaw = stripe(v-0.35-u*0.37,0.166-u*0.55)*fill_shape(0.264-u);
			float tooth = fill_shape(abs(v-0.35-u*0.37)-abs(fract(u*47.0)-0.5)*0.24);
			c = mix(c,mix(SCARLET,MILK,tooth),jaw);
			vec2 eye = (uv-vec2(0.127,0.68))*ratio;
			float brow = disc_mark(eye,0.115);
			c = mix(c,mix(SUN,INK,disc_mark(eye,0.056)),brow);
			a = max(a,max(jaw,brow));
		} else {
			vec2 p = (uv-vec2(0.636,0.49))*ratio;
			float roundel = disc_mark(p,0.207);
			c = mix(c,mix(part == 39 ? SCARLET : NAVAL,MILK,star_mark(p,0.18)),roundel);
			a = max(a,roundel);
		}
	}
	return vec4(c,a);
}
