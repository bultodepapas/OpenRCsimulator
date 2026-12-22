// Seven swept feathers or the orbital ceramic shell.
vec4 decoration(vec2 uv, vec2 ratio, inout float metal, inout float gloss) {
	float u = uv.x;
	float v = uv.y;
	bool body = cut.x == 0.0;
	vec3 c = MILK;
	if (part >= 56) {
		float tile = body ? fill_shape(0.33-v) : fill_shape(underside-0.35);
		c = mix(base_color,INK,max(tile,fill_shape(0.09-(body ? u : v))));
		if (body) {
			vec2 p = vec2(fract(u*12.0)-0.5,(v-0.63)*1.3);
			c = mix(c,NAVAL,disc_mark(p,0.108));
			c = mix(c,INK,disc_mark((uv-vec2(0.157,0.79))*vec2(3.8,1.4),0.234));
		}
		if (part >= 57) {
			vec2 cell = uv * ratio * 15.0;
			float ash = fract(sin(dot(floor(cell),vec2(11.8,75.4)))*413.2);
			float near_view = 1.0-smoothstep(0.2,0.8,length(fwidth(cell)));
			c *= 1.0 - 0.22*ash*near_view;
			if (fine_detail) {
				vec2 d = abs(fract(cell)-0.5);
				c *= 1.0-0.25*near_view*stripe(max(d.x,d.y)-0.5,0.026);
			}
			if (part == 58) {
				float burn = 1.0-smoothstep(0.03,0.34,(body ? u : v)+0.04*sin(52.0*u));
				c = mix(c,vec3(0.198,0.08,0.035),burn*0.69);
			}
		}
		return vec4(c,1.0);
	}
	if (body) {
		float bend = part >= 50 ? 0.34 * max(u-0.54,0.0) : 0.0;
		float d = v-0.55-0.08*sin(5.0*u);
		c = mix(c,NAVAL,stripe(d,0.069+bend));
		c = mix(c,SCARLET,stripe(d+0.108+bend,0.029));
		if (part >= 48) {
			float head = fill_shape((part >= 52 ? 0.41 : 0.32)-u-0.11*abs(v-0.61));
			c = mix(c,part == 48 ? vec3(0.009,0.118,0.077) : vec3(0.02,0.199,0.56),head);
			vec2 eye = (uv-vec2(0.175,0.68))*ratio;
			c = mix(c,MILK,disc_mark(eye,part >= 52 ? 0.159 : 0.107));
			c = mix(c,INK,disc_mark(eye,0.067));
			c = mix(c,part >= 54 ? SCARLET : SUN,fill_shape((part >= 54 ? 0.14 : 0.21)-u-0.44*abs(v-0.41)));
			if (part >= 50) {
				float fan = stripe(fract((d+0.5)*10.0-2.0*u)-0.5,0.31);
				c = mix(c,SUN,fan*fill_shape(u-0.62)*stripe(d,bend+0.051));
			}
		}
	} else {
		float curve = part == 46 ? 0.0 : 0.085*sin(3.14*v);
		float x = fract(7.0*(u-curve))-0.5;
		float feather = fill_shape(0.47-abs(x)-0.52*pow(abs(v-0.54)*1.73,3.0));
		vec3 color = mix(SCARLET,SUN,u);
		if (part >= 48) { color = mix(vec3(0.96,0.18,0.114),vec3(0.205,0.06,0.435),u); }
		if (part >= 51) { color = mix(color,vec3(0.018,0.211,0.72),smoothstep(0.41,0.94,u)); }
		if (part >= 47 && underside > 0.0) { c = NAVAL; }
		if (part >= 53 && underside > 0.0) { color = mix(SCARLET,SUN,v); }
		c = mix(c,color,feather);
		if (fine_detail) { c = mix(c,MILK,feather*stripe(x,0.023)); }
	}
	return vec4(c,part == 55 ? 0.54 : 1.0);
}
