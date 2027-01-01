shader_type spatial;
render_mode cull_disabled;
// Hair. kind 0: layers over the scalp (UV in metres, UV2.x the layer, UV2.y how thick it grows). kind 1: loose locks (UV across and along).
uniform sampler2D strands : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 dye : source_color = vec3(.05, .045, .042);
uniform vec3 gleam : source_color = vec3(.45, .42, .40);
uniform vec2 tiles = vec2(24.0, 3.0);
uniform int kind = 0;
uniform float spread = .11;       // how much of the strand picture one lock shows
uniform float curly = 0.0;
uniform float rows = 0.0;          // cornrows: plaits side by side, this many in a metre
varying vec3 along;
varying float strand;              // light and dark hairs inside a lock's shine
void fragment() {
	vec4 t;
	float root = 1.0;
	if (kind == 0) {
		t = texture(strands, UV * tiles);
		vec4 t2 = texture(strands, UV * tiles * vec2(2.7, 2.3) + .37);
		float grow = smoothstep(.12, .75, UV2.y + (t2.a - .5) * .55);
		float height = mix(t.a, t2.a, mix(.25, .30, curly)) * grow;
		if (rows > 0.0) {
			float across = abs(fract(UV.x * rows) * 2.0 - 1.0);
			float plait = .75 + .25 * sin(UV.y * 900.0 + across * 5.0);
			height = grow * (1.0 - across * across * 1.15) * plait * mix(.8, 1.0, t.a);
		}
		if (UV2.x > 0.0 && height < UV2.x * .86 + .02) { discard; }
		if (UV2.x == 0.0 && grow < .3) { discard; }
		root = mix(.60, 1.0, UV2.x);
	} else {
		t = texture(strands, vec2(UV.x * spread + UV2.x * 7.31, UV.y * .55 + UV2.x));
		float rim = 1.0 - pow(abs(UV.x * 2.0 - 1.0), 3.0), tip = smoothstep(.55, 1.0, UV.y);
		rim *= mix(.25, 1.0, smoothstep(0.0, .22, UV.y - (t.b - .5) * .16));
		if (t.a * rim < (spread > .2 ? .13 : .22) + tip * (spread > .2 ? .45 : .62)) { discard; }
		root = mix(spread > .2 ? .78 : .55, 1.0, smoothstep(0.0, .3, UV.y));
	}
	if (!FRONT_FACING && !(kind == 1 && spread > .2)) { NORMAL = -NORMAL; }
	vec3 vx = dFdx(VERTEX), vy = dFdy(VERTEX);
	vec2 ux = dFdx(UV), uy = dFdy(UV);
	vec3 tv = (vy * ux.x - vx * uy.x) * sign(ux.x * uy.y - uy.x * ux.y + 1e-12);
	along = normalize(tv + vec3(1e-7, 0.0, 0.0));
	if (kind == 1 && spread > .2) { along = normalize(TANGENT + vec3(1e-7, 0.0, 0.0)); }
	vec3 side = normalize(cross(along, NORMAL));
	if (curly > .5) { along = normalize(along + side * (t.r - .5) * 6.0); }
	NORMAL = normalize(NORMAL + side * (t.r - .5) * .8 + (curly > .5 ? along * (t.g - .5) * 1.1 : vec3(0.0)));
	ALBEDO = dye * (curly < .5 && (kind == 0 || spread > .2) ? mix(.6, 1.4, t.b) : mix(.3, 1.8, t.b)) * root;
	if (kind == 1 && spread > .2) { ALBEDO *= mix(.45, 1.5, t.r) * mix(.7, 1.3, UV2.x); }
	ROUGHNESS = .55;
	SPECULAR = .3;
	strand = kind == 1 && spread > .2 ? mix(.05, 1.1, t.r * t.b * 1.6) * mix(.35, 1.0, root) : -1.0;
	AO = root;
	AO_LIGHT_AFFECT = .6;
}
void light() {
	float nl = dot(NORMAL, LIGHT);
	bool lock = strand > -.5;
	DIFFUSE_LIGHT += clamp(lock ? nl * .55 + .45 : nl * .8 + .2, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float a = dot(normalize(along + NORMAL * .10), h), b = dot(normalize(along - NORMAL * .12), h);
	float s1 = pow(max(1.0 - a * a, 0.0), 70.0), s2 = pow(max(1.0 - b * b, 0.0), 14.0);
	float lit = lock ? smoothstep(-.5, .5, nl) * max(strand, 0.0) * .8 : smoothstep(-.1, .35, nl);
	SPECULAR_LIGHT += (vec3(s1 * .018) + gleam * s2 * .018) * lit * ATTENUATION * LIGHT_COLOR * (curly > .5 ? .5 : 1.0);
}
