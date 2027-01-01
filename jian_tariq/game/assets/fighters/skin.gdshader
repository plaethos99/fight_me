shader_type spatial;
render_mode cull_back;
// Skin: pores, sweat, blood warmth where light turns into shadow, and darker roots under the hair.
uniform sampler2D paint : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D pores : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tone : source_color = vec3(1.0);
uniform vec3 roots : source_color = vec3(.03, .025, .022);
uniform sampler2D bumps : repeat_enable, filter_linear_mipmap_anisotropic;   // the body's own muscle and vein map
uniform float bumpy = 0.0;
uniform float pore_tiles = 26.0;   // tiles across the picture; one tile is 5.5 cm of skin
uniform float relief = .28;
uniform float rough = .5;
uniform float wet = .5;
uniform sampler2D face : source_color, repeat_disable, filter_linear_mipmap_anisotropic;      // the close-up painting of the face
uniform sampler2D face_lines : repeat_disable, filter_linear_mipmap_anisotropic;    // slope of pores and folds, shine, where it counts
uniform vec4 face_at = vec4(0.0);  // where it lies in the picture of the whole body: corner and size; no size, no face
uniform float face_metres = 1.0;
uniform float face_relief = 1.0;
varying float open_;
void fragment() {
	vec4 a = texture(paint, UV), p = texture(pores, UV * pore_tiles), big = texture(pores, UV * 5.3);
	vec4 lines = vec4(.5, .5, 0.0, 0.0);
	if (face_at.z > 0.0) {
		vec2 q = (UV - face_at.xy) / face_at.zw, e = min(q, 1.0 - q);
		a.rgb = mix(a.rgb, texture(face, q).rgb, smoothstep(0.0, .03, min(e.x, e.y)));
		lines = mix(lines, texture(face_lines, q), step(0.0, min(e.x, e.y)));
	}
	float deep = clamp(UV2.y * 1.15, 0.0, 1.1);
	vec3 c = mix(vec3(dot(a.rgb, vec3(.35, .5, .15))), a.rgb, .90) * .92 * tone * mix(.86, 1.14, p.b) * mix(.90, 1.10, big.b);
	c *= mix(vec3(.74, .62, .58), vec3(1.0), max(smoothstep(.25, .85, deep), lines.a * .6));
	float hair = smoothstep(.15, .85, UV2.x + (p.a - .5) * .5);
	c = mix(c, roots, hair * .88);
	float eye = smoothstep(.6, .9, lines.b);      // painted eyes: wet, open to the light, with a glint
	c = mix(c, a.rgb * 1.2, eye);
	deep = mix(deep, 1.0, eye);
	ALBEDO = c;
	vec3 vx = dFdx(VERTEX), vy = dFdy(VERTEX);
	vec2 ux = dFdx(UV), uy = dFdy(UV);
	vec2 s = (p.rg - .5) * relief * .055 * pore_tiles * (1.0 - lines.a * .55) + (lines.rg - .5) * 2.0 * face_metres * face_relief * lines.a;
	if (bumpy > 0.0) {
		vec2 b = texture(bumps, UV).rg * 2.0 - 1.0;
		s += vec2(-b.x, b.y) * bumpy * .055 * pore_tiles;
	}
	vec3 r1 = cross(vy, NORMAL), r2 = cross(NORMAL, vx);
	float det = dot(vx, r1);
	NORMAL = normalize(abs(det) * NORMAL - sign(det) * (dot(s, ux) * r1 + dot(s, uy) * r2) );
	float sweat = smoothstep(.50, .78, big.a) * wet;
	ROUGHNESS = clamp(rough + (p.a - .5) * .25 - sweat * .20 + hair * .3, .26, .95);
	ROUGHNESS = mix(ROUGHNESS, .12, lines.b);
	SPECULAR = .42;
	EMISSION = vec3(.9, .95, 1.0) * eye * .30 * pow(max(dot(NORMAL, normalize(VIEW + vec3(-.22, .30, 0.0))), 0.0), 260.0);
	open_ = deep;
}
void light() {
	float nl = dot(NORMAL, LIGHT);
	vec3 soft = vec3(.07, .052, .045);
	vec3 d = clamp((vec3(nl) + soft) / (1.0 + soft), 0.0, 1.0);
	float occ = mix(.45, 1.0, clamp(open_, 0.0, 1.0));
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI * occ;
	if (nl > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		float nh = clamp(dot(NORMAL, h), 0.0, 1.0), nv = max(dot(NORMAL, VIEW), .08), vh = clamp(dot(VIEW, h), 0.0, 1.0);
		float f = .028 + .972 * pow(1.0 - vh, 5.0), sp = 0.0;
		for (int i = 0; i < 2; i++) {
			float r = i == 0 ? ROUGHNESS : ROUGHNESS * .62;
			float a2 = r * r * r * r, k = nh * nh * (a2 - 1.0) + 1.0;
			sp += (i == 0 ? .72 : .28) * a2 / (PI * k * k) * .25 / mix(2.0 * nl * nv, nl + nv, r * r) * 2.0;
		}
		SPECULAR_LIGHT += min(sp * f * nl, 3.0) * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT * occ;
	}
}
