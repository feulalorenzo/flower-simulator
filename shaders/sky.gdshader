// Cielo semi-realistico: scattering atmosferico approssimato (Rayleigh + Mie),
// disco solare con oscuramento al bordo, strato di nuvole animato illuminato dal sole.
// La direzione del sole viene presa dalla DirectionalLight3D della scena.
shader_type sky;

group_uniforms atmosphere;
uniform vec3 rayleigh_color : source_color = vec3(0.36, 0.55, 0.85);
uniform float rayleigh_strength : hint_range(0.0, 4.0) = 0.85;
uniform vec3 mie_color : source_color = vec3(1.0, 0.86, 0.66);
uniform float mie_strength : hint_range(0.0, 4.0) = 0.9;
uniform float mie_eccentricity : hint_range(0.0, 0.99) = 0.8;
uniform vec3 horizon_color : source_color = vec3(0.78, 0.84, 0.9);
uniform float horizon_softness : hint_range(0.01, 1.0) = 0.3;
uniform vec3 ground_color : source_color = vec3(0.28, 0.3, 0.26);
uniform float exposure : hint_range(0.0, 8.0) = 1.15;
group_uniforms;

group_uniforms sun;
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.78);
uniform float sun_disk_size : hint_range(0.0, 0.1) = 0.0105;
uniform float sun_disk_intensity : hint_range(0.0, 200.0) = 40.0;
group_uniforms;

group_uniforms clouds;
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D cloud_detail : filter_linear_mipmap, repeat_enable;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.48;
uniform float cloud_softness : hint_range(0.01, 0.5) = 0.2;
uniform float cloud_scale = 0.32;
uniform float cloud_detail_scale = 1.9;
uniform vec2 cloud_wind = vec2(0.006, 0.0025);
uniform vec3 cloud_light_color : source_color = vec3(1.0, 0.97, 0.92);
uniform vec3 cloud_shadow_color : source_color = vec3(0.52, 0.58, 0.68);
uniform float cloud_opacity : hint_range(0.0, 1.0) = 0.92;
uniform float cloud_silver_lining : hint_range(0.0, 4.0) = 1.4;
group_uniforms;

// Pilotati da scripts/weather.gd: cielo coperto (nuvoloso / pioggia / neve)
group_uniforms weather;
uniform float overcast : hint_range(0.0, 1.0) = 0.0;
uniform vec3 overcast_color : source_color = vec3(0.6, 0.63, 0.68);
uniform float lightning : hint_range(0.0, 1.0) = 0.0;   // lampo durante i temporali
group_uniforms;


vec3 sun_direction() {
	// LIGHT0_DIRECTION punta verso il sole
	if (LIGHT0_ENABLED) {
		return normalize(LIGHT0_DIRECTION);
	}
	return normalize(vec3(-0.45, 0.38, -0.8));
}

float hg_phase(float cos_t, float g) {
	float g2 = g * g;
	return (1.0 - g2) / (4.0 * PI * pow(1.0 + g2 - 2.0 * g * cos_t, 1.5));
}

vec3 atmosphere(vec3 dir, vec3 sun, out float horizon_mask) {
	float y = dir.y;
	float sun_h = clamp(sun.y, -0.2, 1.0);
	float cos_t = dot(dir, sun);

	// massa d'aria: aumenta verso l'orizzonte
	float air = 1.0 / (max(y, 0.0) + 0.06);
	air = min(air, 14.0);

	// Rayleigh: blu allo zenit, più chiaro e desaturato all'orizzonte
	float ray_phase = 0.75 * (1.0 + cos_t * cos_t);
	vec3 extinction = exp(-vec3(0.18, 0.32, 0.62) * air * 0.22);
	vec3 sky = rayleigh_color * rayleigh_strength * ray_phase * (1.0 - extinction * 0.55);
	horizon_mask = smoothstep(horizon_softness, 0.0, y);
	sky = mix(sky, horizon_color * (0.8 + 0.4 * sun_h), horizon_mask * 0.85);

	// arrossamento quando il sole è basso
	vec3 low_sun = vec3(1.0, 0.62, 0.38);
	float sunset = smoothstep(0.35, 0.0, sun_h);
	sky = mix(sky, sky * low_sun * 1.4, sunset * horizon_mask);

	// Mie: alone attorno al sole
	vec3 mie = mie_color * mie_strength * hg_phase(cos_t, mie_eccentricity) * (0.35 + horizon_mask);
	sky += mie * mix(vec3(1.0), low_sun, sunset);

	// luminosità generale legata all'altezza del sole
	sky *= smoothstep(-0.15, 0.25, sun_h) * 0.9 + 0.1;
	return sky;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun = sun_direction();
	float horizon_mask;
	vec3 col = atmosphere(dir, sun, horizon_mask);

	// cielo coperto: il blu si spegne verso un grigio diffuso, più chiaro all'orizzonte
	float sun_vis = 1.0 - overcast;
	vec3 grey = overcast_color * (0.45 + 0.55 * max(sun.y, 0.0)) * mix(0.85, 1.12, horizon_mask);
	col = mix(col, grey, overcast * 0.9);

	// suolo sotto l'orizzonte (di solito coperto dal terreno)
	float below = smoothstep(0.0, -0.06, dir.y);
	col = mix(col, ground_color * (0.4 + 0.6 * max(sun.y, 0.0)), below);

	// disco solare (non nelle passate a mezza risoluzione / cubemap, solo nell'immagine finale)
	float cos_t = dot(dir, sun);
	float sun_angle = acos(clamp(cos_t, -1.0, 1.0));
	if (!AT_CUBEMAP_PASS && sun_angle < sun_disk_size) {
		float r = sun_angle / sun_disk_size;
		float limb = pow(max(1.0 - r * r, 0.0), 0.35);
		col += sun_color * sun_disk_intensity * limb * (1.0 - below) * sun_vis * sun_vis;
	}

	// nuvole: proiezione su un piano alto, sfumate verso l'orizzonte
	if (dir.y > 0.0) {
		vec2 uv = dir.xz / (dir.y + 0.12) * cloud_scale;
		vec2 drift = cloud_wind * TIME;
		float n = texture(cloud_noise, uv + drift).r;
		float d = texture(cloud_detail, uv * cloud_detail_scale + drift * 1.7).r;
		float shape = n * 0.75 + d * 0.35;
		float density = smoothstep(1.0 - cloud_coverage, 1.0 - cloud_coverage + cloud_softness, shape);

		// auto-ombreggiatura: campiono verso il sole
		vec2 to_sun = normalize(sun.xz + vec2(1e-4)) * 0.035;
		float n2 = texture(cloud_noise, uv + drift + to_sun).r * 0.75
				+ texture(cloud_detail, (uv + to_sun) * cloud_detail_scale + drift * 1.7).r * 0.35;
		float occl = smoothstep(1.0 - cloud_coverage, 1.0 - cloud_coverage + cloud_softness * 2.5, n2);
		float light = clamp(1.0 - occl * 0.75 + (1.0 - density) * 0.3, 0.0, 1.0);

		vec3 c_lit = cloud_light_color * sun_color * (1.2 + 0.6 * max(sun.y, 0.0)) * (1.0 - overcast * 0.45);
		vec3 c_dark = cloud_shadow_color * (0.55 + 0.45 * max(sun.y, 0.0)) * (1.0 - overcast * 0.3);
		vec3 ccol = mix(c_dark, c_lit, light);
		// bordi luminosi controluce
		float silver = pow(max(cos_t, 0.0), 12.0) * (1.0 - density) * cloud_silver_lining * sun_vis;
		ccol += sun_color * silver * 2.0;
		// prospettiva aerea sulle nuvole lontane
		float far = smoothstep(0.35, 0.0, dir.y);
		ccol = mix(ccol, col, far * 0.75);
		float fade = smoothstep(0.0, 0.08, dir.y);
		col = mix(col, ccol, density * cloud_opacity * fade);
	}

	// lampo: illumina tutto il cielo, di più in alto dove stanno le nuvole
	col += vec3(0.82, 0.86, 1.0) * lightning * (1.2 + 1.8 * clamp(dir.y, 0.0, 1.0));

	COLOR = col * exposure;
}
