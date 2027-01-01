shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Woven cloth and leather at true size. UV and UV2.x carry the point on the body in metres, UV2.y how deep it sits in a fold.
uniform sampler2D weave : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wear : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 dye : source_color = vec3(.3);
uniform vec3 worn : source_color = vec3(.4);
uniform float threads = 16.0;      // tiles in a metre
uniform float relief = .5;
uniform float crumple = .35;
uniform float wash = .5;           // how much the colour has worn off on the high places
uniform float rough = .9;
uniform float shine = .2;
uniform float mud_top = .0;        // height up to which street dirt has climbed
uniform vec4 tint = vec4(0.0);
uniform vec4 seams[8];             // stitched lines, from xy to zw, on the front (|x|, height)
uniform int seam_count = 0;
uniform float wraps = 0.0;         // bandage turns in a metre
varying vec3 rest;
void vertex() { rest = vec3(UV, UV2.x); }
void fragment() {
	vec3 px = dFdx(rest), py = dFdy(rest);
	vec3 n = normalize(cross(px, py) + vec3(1e-9));
	vec3 w = pow(abs(n), vec3(5.0)); w /= w.x + w.y + w.z;
	vec4 ax = texture(weave, rest.zy * threads), ay = texture(weave, rest.xz * threads), az = texture(weave, rest.xy * threads);
	vec4 bx = texture(wear, rest.zy * 2.6), by = texture(wear, rest.xz * 2.6), bz = texture(wear, rest.xy * 2.6);
	vec3 slope = relief * (vec3(0.0, ax.g - .5, ax.r - .5) * w.x + vec3(ay.r - .5, 0.0, ay.g - .5) * w.y + vec3(az.rg - .5, 0.0) * w.z)
		+ crumple * (vec3(0.0, bx.g - .5, bx.r - .5) * w.x + vec3(by.r - .5, 0.0, by.g - .5) * w.y + vec3(bz.rg - .5, 0.0) * w.z);
	float thread = (ax.b * w.x + ay.b * w.y + az.b * w.z) * 2.0;
	float patchy = bx.b * w.x + by.b * w.y + bz.b * w.z;
	float fold = clamp(UV2.y * 1.15, 0.0, 1.15);
	vec3 c = mix(dye, worn, clamp((smoothstep(.90, 1.15, fold) * .8 + (patchy - .5) * 1.6) * wash, 0.0, 1.0)) * mix(.75, 1.0, thread) * thread;
	float line = 0.0;
	if (rest.z > .0) {
		vec2 q = vec2(abs(rest.x), rest.y);
		for (int i = 0; i < seam_count; i++) {
			vec2 a = seams[i].xy, d = seams[i].zw - a;
			float t = clamp(dot(q - a, d) / dot(d, d), 0.0, 1.0);
			vec2 off = q - a - d * t;
			float r = length(off);
			line = max(line, 1.0 - smoothstep(.0012, .0035, r));
			float dash = step(.35, fract(t * length(d) / .006)) * (1.0 - smoothstep(.0006, .0013, abs(r - .0055)));
			c = mix(c, worn * 1.35, dash * .6);
		}
	}
	c *= 1.0 - .55 * line;
	if (wraps > 0.0) {
		float k = fract(rest.y * wraps + rest.x * wraps * .35 + sin(rest.z * 40.0) * .12);
		c *= .62 + .38 * smoothstep(0.0, .16, k);
		slope += normalize(vec3(.35, 1.0, 0.0)) * (.5 * (1.0 - smoothstep(0.0, .2, k)) - .12);
	}
	float mud = (1.0 - smoothstep(mud_top * .25, mud_top + .001, rest.y - (patchy - .5) * .16)) * step(.001, mud_top);
	c = mix(c, vec3(.030, .024, .018), mud * .55);
	c = mix(c, tint.rgb, tint.a);
	c *= mix(.30, 1.0, smoothstep(.25, .95, fold));
	// tilt the surface by the fabric's own slope, worked out in the plane of the screen
	vec3 vx = dFdx(VERTEX), vy = dFdy(VERTEX);
	vec3 r1 = cross(vy, NORMAL), r2 = cross(NORMAL, vx);
	float det = dot(vx, r1);
	vec3 g = sign(det) * (dot(slope, px) * r1 + dot(slope, py) * r2);
	NORMAL = normalize(abs(det) * NORMAL - g);
	ALBEDO = c;
	ROUGHNESS = clamp(rough - mud * .15 - (thread - 1.0) * .1, .2, 1.0);
	SPECULAR = shine;
	AO = clamp(fold * 1.05 - .05, 0.1, 1.0);
	AO_LIGHT_AFFECT = .55;
}
