// Erba semi-realistica per le istanze di Terrain3D.
// Vento con raffiche, traslucenza controluce, variazione di colore per ciuffo,
// occlusione alla base e normali "arrotondate" per evitare il look a cartoncino.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_draw_opaque;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.32;
uniform vec3 tint_base : source_color = vec3(0.30, 0.34, 0.19);
uniform vec3 tint_tip : source_color = vec3(0.74, 0.76, 0.48);
uniform vec3 tint_dry : source_color = vec3(0.92, 0.78, 0.5);
uniform float dry_amount : hint_range(0.0, 1.0) = 0.5;
uniform float color_variation : hint_range(0.0, 1.0) = 0.35;
uniform float brightness : hint_range(0.0, 4.0) = 1.7;
uniform float clump_height = 0.48;           // altezza della mesh (metri) usata per normalizzare
uniform float base_ao : hint_range(0.0, 1.0) = 0.6;
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
uniform float specular_amount : hint_range(0.0, 1.0) = 0.12;
uniform vec3 backlight_color : source_color = vec3(0.45, 0.5, 0.18);
uniform float normal_roundness : hint_range(0.0, 1.0) = 0.5;

group_uniforms wind;
uniform vec2 wind_direction = vec2(0.8, -0.6);
uniform float wind_strength : hint_range(0.0, 1.0) = 0.12;
uniform float wind_speed = 1.3;
uniform float gust_strength : hint_range(0.0, 1.0) = 0.22;
uniform float gust_scale = 0.045;
uniform float gust_speed = 0.12;
uniform sampler2D gust_noise : filter_linear_mipmap, repeat_enable;
group_uniforms;

// Valori globali pilotati da scripts/weather.gd (dichiarati in project.godot)
global uniform float weather_wind;       // moltiplicatore dell'ampiezza del vento
global uniform float weather_wind_time;  // tempo extra accumulato quando il vento accelera
global uniform float weather_snow;       // accumulo di neve 0..1
global uniform float weather_wet;        // bagnato 0..1
// Onda d'urto (scripts/ending.gd): anello che si allarga e piega l'erba verso l'esterno
global uniform vec3 shockwave_origin;
global uniform float shockwave_radius;
global uniform float shockwave_strength;

varying float v_height;
varying vec3 v_color;
varying float v_rand;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	vec3 inst = MODEL_MATRIX[3].xyz;   // origine del ciuffo in coordinate mondo
	float h = clamp(VERTEX.y / clump_height, 0.0, 1.0);
	v_height = h;

	// colore per ciuffo
	float r1 = hash12(inst.xz * 1.37);
	float r2 = hash12(inst.zx * 0.71 + 13.1);
	v_rand = r1;
	float dry = smoothstep(0.35, 0.85, texture(gust_noise, inst.xz * 0.012).r) * dry_amount;
	vec3 base = tint_base * mix(1.0 - color_variation, 1.0 + color_variation * 0.5, r1);
	vec3 tip = mix(tint_tip, tint_dry, dry + r2 * 0.25 * dry_amount);
	v_color = mix(base, tip, smoothstep(0.0, 0.9, h));

	// vento: oscillazione + raffiche che scorrono sul prato
	vec2 wd = normalize(wind_direction);
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME + weather_wind_time;
	float gust = texture(gust_noise, wpos.xz * gust_scale - wd * t * gust_speed).r;
	gust = smoothstep(0.3, 0.85, gust);
	float sway = sin(t * wind_speed + dot(wpos.xz, wd) * 0.9 + r1 * 6.283) * 0.5
			+ sin(t * wind_speed * 2.3 + wpos.x * 2.1 + r2 * 6.283) * 0.18;
	float bend = (wind_strength * (0.6 + sway) + gust_strength * gust) * weather_wind;
	bend = min(bend, 0.7) * h * h;
	vec3 offset_world = vec3(wd.x, 0.0, wd.y) * bend * clump_height * 1.4;
	offset_world.y -= bend * bend * clump_height * 0.6;   // abbassamento quando si piega
	if (shockwave_strength > 0.0) {
		vec2 away = inst.xz - shockwave_origin.xz;
		float dist = length(away);
		float ring = exp(-pow((dist - shockwave_radius) / 7.0, 2.0)) * shockwave_strength;
		vec2 push = away / max(dist, 0.001) * ring * h * h * clump_height * 1.3;
		offset_world += vec3(push.x, -ring * h * h * clump_height * 0.45, push.y);
	}
	// porta lo spostamento nello spazio locale dell'istanza
	VERTEX += (inverse(MODEL_MATRIX) * vec4(offset_world, 0.0)).xyz;

	// normali verso l'alto: luce più morbida e uniforme sul ciuffo
	vec3 up_local = normalize((inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, up_local, normal_roundness));
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	vec3 col = tex.rgb * v_color * brightness;
	float ao = mix(1.0 - base_ao, 1.0, smoothstep(0.0, 0.7, v_height));
	col *= ao;
	// pioggia: erba più scura e lucida; neve: punte che si imbiancano a chiazze
	col *= 1.0 - weather_wet * 0.25;
	float snow = clamp(weather_snow * 1.5 - v_rand * 0.5, 0.0, 1.0) * smoothstep(0.1, 0.8, v_height);
	col = mix(col, vec3(0.8, 0.82, 0.86), snow * 0.85);
	ALBEDO = col;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ALPHA_ANTIALIASING_EDGE = alpha_scissor;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(albedo_texture, 0));
	ROUGHNESS = mix(roughness, 0.4, weather_wet * (1.0 - snow));
	SPECULAR = mix(specular_amount, 0.35, weather_wet) * ao;
	AO = ao;
	AO_LIGHT_AFFECT = 0.4;
	BACKLIGHT = backlight_color * smoothstep(0.1, 1.0, v_height) * (1.0 - snow);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
