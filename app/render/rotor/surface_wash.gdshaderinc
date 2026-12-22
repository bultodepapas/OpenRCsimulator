// One active aircraft, in the same world frame as wind_vec. xy is the
// centre on XZ, z the spreading radius in metres, w the surface response.
global uniform vec4 openrc_rotor_wash;

// A nonzero XZ axis selects a propeller jet instead of radial downwash.
global uniform vec2 openrc_prop_axis;

vec2 propeller_outflow(vec2 p, float clock_s) {
	float behind = dot(p, openrc_prop_axis);
	if (behind <= 0.0 || behind >= 13.0) return vec2(0.0);
	vec2 side = vec2(-openrc_prop_axis.y, openrc_prop_axis.x);
	float lateral = dot(p, side) / (0.85 + 0.16 * behind);
	if (abs(lateral) >= 1.35) return vec2(0.0);
	float eddy = sin(2.4 * behind + 1.6 * lateral - TAU * fract(clock_s * 3.0));
	float edge = 1.0 - smoothstep(0.32, 1.35, abs(lateral + 0.12 * eddy));
	float reach = smoothstep(0.0, 2.5, behind) * (1.0 - smoothstep(4.0, 13.0, behind));
	vec2 flow = openrc_prop_axis + side * (0.25 * lateral + 0.12 * eddy);
	return flow * (openrc_rotor_wash.w * reach * edge * (0.80 + 0.18 * eddy));
}

// Radial outflow breaks up into advecting lobes. The fixed spatial phase
// keeps the small eddies on the field as the disc moves past. Frequencies
// are exact multiples of 1/1024 Hz to match the accepted clock wrap.
vec2 rotor_outflow(vec2 point, float clock_s) {
	if (openrc_rotor_wash.w <= 0.0) return vec2(0.0);
	vec2 p = (point - openrc_rotor_wash.xy) / max(openrc_rotor_wash.z, 0.01);
	if (dot(openrc_prop_axis, openrc_prop_axis) > 0.5) return propeller_outflow(p, clock_s);
	float r2 = dot(p, p);
	if (r2 >= 6.25) return vec2(0.0);
	float r = sqrt(r2);
	float curl = sin(dot(point, vec2(6.3, -4.8)) - TAU * fract(clock_s * 0.75));
	float ripple = sin(12.0 * r + 1.8 * curl - TAU * fract(clock_s * 2.25));
	float envelope = smoothstep(0.0, 0.66, r) * (1.0 - smoothstep(0.87, 2.5, r));
	vec2 flow = p + vec2(-p.y, p.x) * (0.17 * curl);
	return flow * (openrc_rotor_wash.w * envelope * (0.76 + 0.21 * ripple) / max(r, 0.001));
}

// Imported plants have uniform scale and a local Y stem. Convert the
// direction only, so a random plant yaw never rotates the wash.
vec2 rotor_lean(mat4 model, float base_y, float clock_s) {
	vec2 centre = (model * vec4(0.0, base_y, 0.0, 1.0)).xz;
	vec2 flow = rotor_outflow(centre, clock_s);
	return (transpose(mat3(model)) * vec3(flow.x, 0.0, flow.y)).xz / max(length(model[1].xyz), 0.001);
}
