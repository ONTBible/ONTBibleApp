package com.labibleont.ont.features.printedbible

/**
 * Le cuir, l'or et la lumière, calculés par le GPU. Les deux premiers sont la
 * transposition en GLSL des noyaux Metal d'iOS (`BookShader`) : mêmes
 * constantes, pour que ce soit le même livre.
 */
internal object BookShaders {
    private const val HEADER = """#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
precision highp sampler2DShadow;
"""

    /** Un triangle qui couvre l'image, sans aucun tampon. */
    const val COVER_VERTEX = HEADER + """
void main() {
    vec2 p = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2));
    gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
}
"""

    private const val MATERIAL = """
uniform vec2 size;
uniform vec2 world;
uniform float seed;
uniform float cover;

float saturate_(float x) { return clamp(x, 0.0, 1.0); }

float hash(ivec3 p) {
    uvec3 q = uvec3(p) * uvec3(1597334673u, 3812015801u, 2798796415u);
    uint n = (q.x ^ q.y ^ q.z) * 1597334673u;
    n = (n ^ (n >> 15)) * 2246822519u;
    return float(n ^ (n >> 13)) * (1.0 / 4294967295.0);
}

float noise(vec3 p) {
    ivec3 i = ivec3(floor(p));
    vec3 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    vec4 low = vec4(hash(i), hash(i + ivec3(1,0,0)), hash(i + ivec3(0,1,0)), hash(i + ivec3(1,1,0)));
    vec4 high = vec4(hash(i + ivec3(0,0,1)), hash(i + ivec3(1,0,1)), hash(i + ivec3(0,1,1)), hash(i + ivec3(1,1,1)));
    vec4 z = mix(low, high, f.z);
    vec2 y = mix(z.xz, z.yw, f.x);
    return mix(y.x, y.y, f.y) * 2.0 - 1.0;
}

float clouds(vec3 p, int octaves) {
    float sum = 0.0, amount = 0.5;
    for (int i = 0; i < octaves; i++) {
        sum += amount * noise(p);
        p = p * 2.03 + 17.17;
        amount *= 0.5;
    }
    return sum;
}

// Des cellules semées au hasard : la distance entre la plus proche et la
// suivante s'annule sur le pli qui sépare deux grains.
float pebble(vec2 p, float s) {
    ivec2 cell = ivec2(floor(p));
    float first = 9.0, second = 9.0;
    for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) {
        ivec2 c = cell + ivec2(x, y);
        vec2 centre = vec2(c) + vec2(hash(ivec3(c, int(s))), hash(ivec3(c, int(s) + 41)));
        float d = length(p - centre);
        if (d < first) { second = first; first = d; }
        else if (d < second) { second = d; }
    }
    return sqrt(smoothstep(0.0, 0.62, second - first));
}

struct Grain { float dome; float fine; float wrinkle; };

Grain grain(vec2 p, float s) {
    vec3 q = vec3(p, s);
    Grain g;
    vec2 warp = 0.55 * vec2(noise(q * 17.0), noise(q * 17.0 + 9.0)) + 0.20 * vec2(noise(q * 53.0), noise(q * 53.0 + 5.0));
    g.dome = pebble(p * 43.0 + warp, s);
    g.fine = pebble(p * 121.0 + 2.0 * warp, s + 7.0);
    float ridge = 1.0 - abs(clouds(q * vec3(4.5, 6.5, 1.0) + 3.0 * noise(q * 2.0), 3) * 1.6);
    g.wrinkle = pow(saturate_(ridge), 18.0);
    return g;
}

// La couture qui court autour d'un plat : sa gorge, et le fil point à point.
vec2 stitch(vec2 p) {
    if (cover < 0.5) return vec2(0.0);
    float spineSide = 0.165, edgeSide = 0.075;
    float left = cover < 1.5 ? spineSide : edgeSide;
    float right = world.x - (cover < 1.5 ? edgeSide : spineSide);
    vec2 low = vec2(left, edgeSide), high = vec2(right, world.y - edgeSide);
    vec2 halfSize = (high - low) / 2.0, from = p - (low + high) / 2.0;
    float radius = 0.075;
    vec2 corner = abs(from) - halfSize + radius;
    float away = length(max(corner, 0.0)) + min(max(corner.x, corner.y), 0.0) - radius;
    float along = corner.x > corner.y ? p.y : p.x;
    float groove = 1.0 - smoothstep(0.004, 0.012, abs(away));
    float dash = smoothstep(0.0, 0.006, 0.019 - abs(fract(along / 0.052) - 0.5) * 0.052);
    float yarn = (1.0 - smoothstep(0.0025, 0.0062, abs(away))) * dash;
    return vec2(groove, yarn);
}

vec3 linear_(vec3 c) {
    return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, vec3(lessThanEqual(c, vec3(0.04045))));
}
"""

    /** Première passe : la hauteur (16 bits sur R et V) et la frappe adoucie (B). */
    const val HEIGHT_FRAGMENT = HEADER + MATERIAL + """
uniform sampler2D blind;
out vec4 result;

// Un masque lu en adoucissant ses bords, comme le cuir cède autour du fer.
float soft(ivec2 at) {
    float sum = 0.0, total = 0.0;
    for (int x = -2; x <= 2; x++) for (int y = -2; y <= 2; y++) {
        ivec2 q = clamp(at + ivec2(x, y), ivec2(0), ivec2(size) - 1);
        float weight = 1.0 / (1.0 + float(x * x + y * y));
        sum += weight * texelFetch(blind, q, 0).r;
        total += weight;
    }
    return sum / total;
}

void main() {
    ivec2 at = ivec2(gl_FragCoord.xy);
    vec2 p = gl_FragCoord.xy / size * world;
    vec3 q = vec3(p, seed);
    float stamped = soft(at);
    Grain g = grain(p, seed);
    float skin = 0.0018 * g.dome + 0.0006 * g.fine + 0.00018 * noise(q * 300.0) - 0.0014 * g.wrinkle;
    vec2 sewn = stitch(p);
    // Le fer écrase le grain là où il appuie.
    float height = skin * (1.0 - 0.82 * stamped) + 0.0045 * clouds(q * 2.1, 3)
        - 0.0165 * stamped - 0.0042 * sewn.x + 0.0058 * sewn.y;
    float packed_ = floor(clamp((height + 0.04) / 0.08, 0.0, 1.0) * 65535.0 + 0.5);
    result = vec4(floor(packed_ / 256.0) / 255.0, mod(packed_, 256.0) / 255.0, stamped, 1.0);
}
"""

    /** Seconde passe : couleur, relief, poli et métal du cuir. */
    const val LEATHER_FRAGMENT = HEADER + MATERIAL + """
uniform sampler2D heights;
layout(location = 0) out vec4 colourOut;
layout(location = 1) out vec4 normalOut;
layout(location = 2) out vec4 surfaceOut;

float heightAt(ivec2 at) {
    vec2 packed_ = texelFetch(heights, clamp(at, ivec2(0), ivec2(size) - 1), 0).rg;
    return (packed_.r * 65280.0 + packed_.g * 255.0) / 65535.0 * 0.08 - 0.04;
}

void main() {
    ivec2 at = ivec2(gl_FragCoord.xy);
    vec2 p = gl_FragCoord.xy / size * world;
    vec3 q = vec3(p, seed);
    float stamped = texelFetch(heights, at, 0).b;
    float du = world.x / size.x, dv = world.y / size.y;
    float east = heightAt(at + ivec2(1, 0)), west = heightAt(at - ivec2(1, 0));
    float north = heightAt(at + ivec2(0, 1)), south = heightAt(at - ivec2(0, 1));
    vec3 normal = normalize(vec3((west - east) / (2.0 * du), (south - north) / (2.0 * dv), 1.0));

    // La palette du thème mystique : le bordeaux du logo, nuagé vers la nuit.
    vec3 colour = linear_(vec3(0.270, 0.096, 0.142));
    float cloud = clouds(q * vec3(2.5, 1.05, 1.0) + 0.6 * noise(q * 2.3), 5) + 0.18 * clouds(q * vec3(10.0, 4.0, 1.0), 3);
    colour = mix(colour, linear_(vec3(0.135, 0.050, 0.082)), smoothstep(-0.10, 0.52, cloud) * 0.46);
    colour = mix(colour, linear_(vec3(0.370, 0.120, 0.180)), smoothstep(-0.02, 0.52, -cloud) * 0.50);
    // La teinture reste dans les plis, les sommets s'usent et s'éclaircissent.
    Grain g = grain(p, seed);
    colour *= 0.80 + 0.25 * g.dome + 0.05 * g.fine;
    colour *= 1.0 - 0.22 * g.wrinkle + 0.05 * noise(q * 140.0);
    // Patiné à la main : les bords des plats sont plus sombres.
    if (cover > 0.5) {
        float margin = min(min(p.x, world.x - p.x), min(p.y, world.y - p.y));
        colour *= mix(0.70, 1.0, smoothstep(0.0, 0.24, margin + 0.04 * clouds(q * 6.0, 3)));
    }
    vec2 sewn = stitch(p);
    colour *= 1.0 - 0.45 * sewn.x * (1.0 - sewn.y);
    colour = mix(colour, linear_(vec3(0.400, 0.205, 0.255)) * (0.9 + 0.2 * noise(q * 400.0)), sewn.y);
    colour = mix(colour, linear_(vec3(0.105, 0.038, 0.062)), 0.78 * stamped);

    float rough = 0.44 - 0.14 * g.dome + 0.08 * clouds(q * 3.5, 3) + 0.08 * g.wrinkle - 0.16 * stamped;
    rough = mix(rough, 0.46, sewn.y);

    colourOut = vec4(colour, 1.0);
    normalOut = vec4(normal * 0.5 + 0.5, 1.0);
    surfaceOut = vec4(saturate_(rough), 0.0, 0.0, 1.0);
}
"""

    /** Les feuillets vus par la tranche : des stries fines, et le sillon entre deux cahiers. */
    const val GILT_FRAGMENT = HEADER + MATERIAL + """
layout(location = 0) out vec4 colourOut;
layout(location = 1) out vec4 normalOut;
layout(location = 2) out vec4 surfaceOut;

float gathering(float x) {
    float near_ = abs(fract(x / 0.047) - 0.5) * 2.0;
    return smoothstep(0.80, 1.0, near_);
}

float leaves(vec2 p) {
    float x = p.x + 0.0026 * noise(vec3(p.y * 2.6, p.x * 1.5, 7.0));
    return 0.50 * noise(vec3(x * 250.0, p.y * 0.7, 1.0)) + 0.30 * noise(vec3(x * 95.0, p.y * 1.4, 2.0))
        - 0.75 * gathering(x);
}

void main() {
    vec2 p = gl_FragCoord.xy / size * world;
    float du = world.x / size.x;
    float here = leaves(p);
    float slope = (leaves(p + vec2(du, 0.0)) - leaves(p - vec2(du, 0.0))) / (2.0 * du);
    vec3 normal = normalize(vec3(-0.0009 * slope, 0.0, 1.0));

    vec3 q = vec3(p, seed);
    // La feuille d'or de la marque, à peine nuancée d'un cahier à l'autre.
    vec3 colour = linear_(vec3(0.804, 0.730, 0.490));
    colour = mix(colour, linear_(vec3(0.700, 0.590, 0.350)), smoothstep(-0.25, 0.45, clouds(q * vec3(9.0, 0.6, 1.0), 3)) * 0.6);
    colour *= 0.94 + 0.13 * here - 0.16 * gathering(p.x);
    float rough = 0.27 + 0.06 * clouds(q * 5.0, 3) - 0.07 * here;

    colourOut = vec4(colour, 1.0);
    normalOut = vec4(normal * 0.5 + 0.5, 1.0);
    surfaceOut = vec4(saturate_(rough), 1.0, 0.0, 1.0);
}
"""

    const val SHADOW_VERTEX = HEADER + """
layout(location = 0) in vec3 position;
uniform mat4 model;
uniform mat4 light;
void main() { gl_Position = light * (model * vec4(position, 1.0)); }
"""

    const val SHADOW_FRAGMENT = HEADER + """
void main() {}
"""

    const val BOOK_VERTEX = HEADER + """
layout(location = 0) in vec3 position;
layout(location = 1) in vec3 normal;
layout(location = 2) in vec3 tangent;
layout(location = 3) in vec2 uv;
uniform mat4 model;
uniform mat4 viewProjection;
uniform mat4 light;
out vec3 atWorld;
out vec3 n;
out vec3 t;
out vec2 texture_;
out vec4 atLight;
void main() {
    vec4 world_ = model * vec4(position, 1.0);
    atWorld = world_.xyz;
    n = mat3(model) * normal;
    t = mat3(model) * tangent;
    texture_ = uv;
    atLight = light * world_;
    gl_Position = viewProjection * world_;
}
"""

    /**
     * Le studio d'iOS (`BookLight`) calculé au lieu d'être une image : de grandes
     * fenêtres douces dans une pièce sombre et chaude, et une lumière rasante
     * venue du haut à gauche qui seule porte ombre.
     */
    const val BOOK_FRAGMENT = HEADER + """
in vec3 atWorld;
in vec3 n;
in vec3 t;
in vec2 texture_;
in vec4 atLight;
uniform sampler2D colours;
uniform sampler2D normals;
uniform sampler2D surfaces;
uniform sampler2DShadow shadows;
uniform vec3 eye;
uniform vec3 sunDirection;
uniform vec3 sunColour;
uniform float diffuseExposure;
uniform float specularExposure;
out vec4 result;

const float PI = 3.14159265;

const vec3 LAMP_DIRECTION[5] = vec3[5](
    normalize(vec3(-0.85, 0.45, 0.65)), normalize(vec3(0.80, 0.20, 0.55)), normalize(vec3(0.0, 1.0, 0.15)),
    normalize(vec3(0.95, 0.15, -0.45)), normalize(vec3(-0.45, 0.25, -0.85)));
const vec2 LAMP_REACH[5] = vec2[5](
    vec2(0.90, 0.09), vec2(0.86, 0.14), vec2(0.82, 0.20), vec2(0.90, 0.08), vec2(0.91, 0.08));
const vec3 LAMP_COLOUR[5] = vec3[5](
    vec3(9.0, 8.6, 8.0), vec3(4.6, 3.9, 2.9), vec3(3.0, 2.8, 2.5), vec3(5.0, 4.0, 2.8), vec3(3.4, 3.1, 2.8));

vec3 room(vec3 d) {
    float up = d.y * 0.5 + 0.5;
    return mix(vec3(0.26, 0.18, 0.18), vec3(0.40, 0.39, 0.42), up);
}

// Ce que le décor renvoie dans une direction, flou d'autant que la surface l'est.
vec3 reflected(vec3 d, float rough) {
    vec3 sum = room(d);
    float spread = rough * rough * 1.2;
    for (int i = 0; i < 5; i++) {
        float reach = cos(min(acos(LAMP_REACH[i].x) + spread, PI));
        float softness = LAMP_REACH[i].y + spread * 0.6;
        float share = clamp((dot(d, LAMP_DIRECTION[i]) - reach) / softness + 0.5, 0.0, 1.0);
        float kept = (1.0 - LAMP_REACH[i].x) / max(1.0 - reach, 1e-3);
        sum += LAMP_COLOUR[i] * share * share * (3.0 - 2.0 * share) * kept;
    }
    return sum;
}

// La lumière reçue par une face mate : chaque fenêtre pèse son angle solide.
vec3 received(vec3 normal) {
    vec3 sum = room(normal);
    for (int i = 0; i < 5; i++) {
        float facing = clamp((dot(normal, LAMP_DIRECTION[i]) + 0.2) / 1.2, 0.0, 1.0);
        sum += LAMP_COLOUR[i] * 2.0 * (1.0 - LAMP_REACH[i].x) * facing;
    }
    return sum;
}

float lit() {
    vec3 p = atLight.xyz / atLight.w * 0.5 + 0.5;
    float texel = 1.0 / float(textureSize(shadows, 0).x);
    float sum = 0.0;
    for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) {
        sum += texture(shadows, vec3(p.xy + vec2(x, y) * texel, p.z - 0.0025));
    }
    return sum / 9.0;
}

// Les teintes restent telles quelles, seules les hautes lumières s'arrondissent :
// une courbe de cinéma rougissait le cuir et délavait l'or.
vec3 shoulder(vec3 x) {
    return mix(x, 1.0 - 0.4 * exp(-(x - 0.6) / 0.4), step(0.6, x));
}

vec3 encoded(vec3 c) {
    return mix(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, c * 12.92, vec3(lessThanEqual(c, vec3(0.0031308))));
}

void main() {
    vec3 geometric = normalize(n);
    vec3 across = normalize(t - geometric * dot(t, geometric));
    vec3 up = cross(geometric, across);
    vec3 local = texture(normals, texture_).xyz * 2.0 - 1.0;
    vec3 N = normalize(across * local.x + up * local.y + geometric * local.z);
    vec3 V = normalize(eye - atWorld);
    vec3 albedo = texture(colours, texture_).rgb;
    vec2 surface = texture(surfaces, texture_).rg;
    // Des stries plus fines qu'un point scintillent : leur dispersion, que la
    // moyenne des normales raccourcit, devient de la rugosité.
    float spread = min(length(local), 1.0);
    float rough = clamp(sqrt(surface.r * surface.r + (1.0 - spread) / spread), 0.08, 1.0);
    float metal = surface.g;
    vec3 f0 = mix(vec3(0.037), albedo, metal);
    vec3 diffuse = albedo * (1.0 - metal);
    float nv = max(dot(N, V), 1e-3);

    vec3 L = sunDirection;
    vec3 H = normalize(L + V);
    float nl = max(dot(N, L), 0.0);
    float nh = max(dot(N, H), 0.0);
    float vh = max(dot(V, H), 0.0);
    float a = rough * rough;
    float d = nh * nh * (a * a - 1.0) + 1.0;
    float D = a * a / (PI * d * d);
    float k = a / 2.0;
    float G = 0.25 / ((nl * (1.0 - k) + k) * (nv * (1.0 - k) + k));
    vec3 F = f0 + (1.0 - f0) * pow(1.0 - vh, 5.0);
    float sun = nl * lit() * smoothstep(-0.05, 0.1, dot(geometric, L));
    vec3 colour = (diffuse / PI + D * G * F) * sunColour * sun;

    // Le décor : la part diffuse, puis son reflet (approximation de Karis).
    colour += diffuse * received(N) * diffuseExposure;
    vec4 r = vec4(-1.0, -0.0275, -0.572, 0.022) * rough + vec4(1.0, 0.0425, 1.04, -0.04);
    float a004 = min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y;
    vec2 brdf = vec2(-1.04, 1.04) * a004 + r.zw;
    colour += (f0 * brdf.x + brdf.y) * reflected(reflect(-V, N), rough) * specularExposure;

    // L'or, réglé sur l'iPhone : la tête des pages recevait trop de la fenêtre
    // du haut, et la tranche vue de biais pas assez de la pièce.
    colour *= 1.0 - 0.25 * metal * max(geometric.y, 0.0);
    colour += f0 * 0.10 * metal * (1.0 - abs(geometric.y));

    result = vec4(encoded(shoulder(colour)), 1.0);
}
"""
}
