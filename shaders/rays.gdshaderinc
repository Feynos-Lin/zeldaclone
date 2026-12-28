// Ray-traced light for this pixel: rgb is what bounces onto it, a is how much open sky it sees.
global uniform sampler2D rays_light : filter_linear, repeat_disable;
global uniform float rays_on;
#define RAYS if (rays_on > 0.5) { vec4 rl = texture(rays_light, SCREEN_UV); EMISSION += ALBEDO * rl.rgb * (0.4 + 0.6 * AO); AO = min(AO, mix(0.06, 1.0, rl.a)); }
