/// Le cuir et l'or, calculés par le GPU : couleur, relief, poli et métal de
/// chaque point. Gardé en source : une bibliothèque Metal compilée demanderait
/// un bundle, que le script de rendu n'a pas.
enum BookShader {
    // ne se traduit pas : source Metal
    static let source = #"""
    #include <metal_stdlib>
    using namespace metal;

    struct Settings { uint width, height; float worldWidth, worldHeight, seed, cover; };

    static float hash(int3 p) {
        uint3 q = uint3(p) * uint3(1597334673u, 3812015801u, 2798796415u);
        uint n = (q.x ^ q.y ^ q.z) * 1597334673u;
        n = (n ^ (n >> 15)) * 2246822519u;
        return float(n ^ (n >> 13)) * (1.0 / 4294967295.0);
    }

    static float noise(float3 p) {
        int3 i = int3(floor(p));
        float3 f = fract(p);
        f = f * f * (3 - 2 * f);
        float4 near = float4(hash(i), hash(i + int3(1,0,0)), hash(i + int3(0,1,0)), hash(i + int3(1,1,0)));
        float4 far = float4(hash(i + int3(0,0,1)), hash(i + int3(1,0,1)), hash(i + int3(0,1,1)), hash(i + int3(1,1,1)));
        float4 z = mix(near, far, f.z);
        float2 y = mix(z.xz, z.yw, f.x);
        return mix(y.x, y.y, f.y) * 2 - 1;
    }

    static float clouds(float3 p, int octaves) {
        float sum = 0, size = 0.5;
        for (int i = 0; i < octaves; i++) {
            sum += size * noise(p);
            p = p * 2.03 + 17.17;
            size *= 0.5;
        }
        return sum;
    }

    // Des cellules semées au hasard : la distance entre la plus proche et la
    // suivante s'annule sur le pli qui sépare deux grains.
    static float pebble(float2 p, float seed) {
        int2 cell = int2(floor(p));
        float first = 9, second = 9;
        for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) {
            int2 c = cell + int2(x, y);
            float2 centre = float2(c) + float2(hash(int3(c, int(seed))), hash(int3(c, int(seed) + 41)));
            float d = length(p - centre);
            if (d < first) { second = first; first = d; }
            else if (d < second) { second = d; }
        }
        // Un sommet bombé et non plat, comme un grain de peau.
        return sqrt(smoothstep(0.0, 0.62, second - first));
    }

    struct Grain { float dome, fine, wrinkle; };

    static Grain grain(float2 p, float seed) {
        float3 q = float3(p, seed);
        Grain g;
        // La peau n'est pas régulière : on tord la grille avant d'y semer.
        float2 warp = 0.55 * float2(noise(q * 17), noise(q * 17 + 9)) + 0.20 * float2(noise(q * 53), noise(q * 53 + 5));
        g.dome = pebble(p * 43 + warp, seed);
        g.fine = pebble(p * 121 + 2 * warp, seed + 7);
        // De rares plis longs, là où le cuir a travaillé.
        float ridge = 1 - abs(clouds(q * float3(4.5, 6.5, 1) + 3 * noise(q * 2), 3) * 1.6);
        g.wrinkle = pow(saturate(ridge), 18);
        return g;
    }

    // La couture qui court autour d'un plat : sa gorge, et le fil point à point.
    static float2 stitch(float2 p, constant Settings &s) {
        if (s.cover < 0.5) return float2(0);
        float spineSide = 0.165, edgeSide = 0.075;
        float left = s.cover < 1.5 ? spineSide : edgeSide;
        float right = s.worldWidth - (s.cover < 1.5 ? edgeSide : spineSide);
        float2 low = float2(left, edgeSide), high = float2(right, s.worldHeight - edgeSide);
        float2 half_ = (high - low) / 2, from = p - (low + high) / 2;
        float radius = 0.075;
        float2 corner = abs(from) - half_ + radius;
        float away = length(max(corner, 0.0)) + min(max(corner.x, corner.y), 0.0) - radius;
        float along = corner.x > corner.y ? p.y : p.x;
        float groove = 1 - smoothstep(0.004, 0.012, abs(away));
        float dash = smoothstep(0.0, 0.006, 0.019 - abs(fract(along / 0.052) - 0.5) * 0.052);
        float yarn = (1 - smoothstep(0.0025, 0.0062, abs(away))) * dash;
        return float2(groove, yarn);
    }

    static float3 linear(float3 c) {
        return select(pow((c + 0.055) / 1.055, 2.4), c / 12.92, c <= 0.04045);
    }

    static float3 encoded(float3 c) {
        c = saturate(c);
        return select(1.055 * pow(c, 1 / 2.4) - 0.055, c * 12.92, c <= 0.0031308);
    }

    // Un masque lu en adoucissant ses bords, comme le cuir cède autour du fer.
    static float soft(device const uchar *mask, constant Settings &s, int2 at) {
        float sum = 0, total = 0;
        for (int x = -2; x <= 2; x++) for (int y = -2; y <= 2; y++) {
            int2 q = clamp(at + int2(x, y) * 1, int2(0), int2(s.width - 1, s.height - 1));
            float weight = 1.0 / (1.0 + float(x * x + y * y));
            sum += weight * float(mask[q.y * s.width + q.x]) / 255.0;
            total += weight;
        }
        return sum / total;
    }

    static float2 place(constant Settings &s, int2 at) {
        return float2((float(at.x) + 0.5) / float(s.width) * s.worldWidth,
                      (1 - (float(at.y) + 0.5) / float(s.height)) * s.worldHeight);
    }

    static float leatherHeight(device const uchar *blind, device const uchar *gold,
                               constant Settings &s, int2 at) {
        float2 p = place(s, at);
        float3 q = float3(p, s.seed);
        float stamped = soft(blind, s, at), gilded = soft(gold, s, at);
        Grain g = grain(p, s.seed);
        float skin = 0.0018 * g.dome + 0.0006 * g.fine + 0.00018 * noise(q * 300) - 0.0014 * g.wrinkle;
        float2 sewn = stitch(p, s);
        // Le fer écrase le grain là où il appuie.
        return skin * (1 - 0.82 * max(stamped, gilded)) + 0.0045 * clouds(q * 2.1, 3)
             - 0.0165 * stamped - 0.0045 * gilded - 0.0042 * sewn.x + 0.0058 * sewn.y;
    }

    static void store(uint index, float3 colour, float3 normal, float rough, float metal,
                      device uchar4 *colours, device uchar4 *normals,
                      device uchar *roughness, device uchar *metallic) {
        colours[index] = uchar4(uchar3(encoded(colour) * 255 + 0.5), 255);
        normals[index] = uchar4(uchar3(saturate(normal * 0.5 + 0.5) * 255 + 0.5), 255);
        roughness[index] = uchar(saturate(rough) * 255 + 0.5);
        metallic[index] = uchar(saturate(metal) * 255 + 0.5);
    }

    kernel void leather(constant Settings &s [[buffer(0)]],
                        device const uchar *blind [[buffer(1)]],
                        device const uchar *gold [[buffer(2)]],
                        device uchar4 *colours [[buffer(3)]],
                        device uchar4 *normals [[buffer(4)]],
                        device uchar *roughness [[buffer(5)]],
                        device uchar *metallic [[buffer(6)]],
                        uint2 pixel [[thread_position_in_grid]]) {
        int2 at = int2(pixel);
        float2 p = place(s, at);
        float3 q = float3(p, s.seed);
        float stamped = soft(blind, s, at), gilded = soft(gold, s, at);

        float du = s.worldWidth / float(s.width), dv = s.worldHeight / float(s.height);
        int2 last = int2(s.width - 1, s.height - 1);
        float east = leatherHeight(blind, gold, s, min(at + int2(1, 0), last));
        float west = leatherHeight(blind, gold, s, max(at - int2(1, 0), int2(0)));
        float north = leatherHeight(blind, gold, s, max(at - int2(0, 1), int2(0)));
        float south = leatherHeight(blind, gold, s, min(at + int2(0, 1), last));
        float3 normal = normalize(float3((west - east) / (2 * du), (south - north) / (2 * dv), 1));

        // Un bordeaux nuagé, teinté à la main, plus sombre dans les plis.
        // La palette du thème mystique (`ONTColors`) : le bordeaux du logo,
        // nuagé vers la nuit.
        float3 colour = linear(float3(0.270, 0.096, 0.142));
        // Des coulées souples, étirées de haut en bas, comme au tampon.
        float cloud = clouds(q * float3(2.5, 1.05, 1) + 0.6 * noise(q * 2.3), 5) + 0.18 * clouds(q * float3(10, 4, 1), 3);
        colour = mix(colour, linear(float3(0.135, 0.050, 0.082)), smoothstep(-0.10, 0.52, cloud) * 0.46);
        colour = mix(colour, linear(float3(0.370, 0.120, 0.180)), smoothstep(-0.02, 0.52, -cloud) * 0.50);
        // La teinture reste dans les plis, les sommets s'usent et s'éclaircissent.
        Grain g = grain(p, s.seed);
        colour *= 0.80 + 0.25 * g.dome + 0.05 * g.fine;
        colour *= 1 - 0.22 * g.wrinkle + 0.05 * noise(q * 140);
        // Patiné à la main : les bords des plats sont plus sombres.
        if (s.cover > 0.5) {
            float margin = min(min(p.x, s.worldWidth - p.x), min(p.y, s.worldHeight - p.y));
            colour *= mix(0.70, 1.0, smoothstep(0.0, 0.24, margin + 0.04 * clouds(q * 6, 3)));
        }
        float2 sewn = stitch(p, s);
        colour *= 1 - 0.45 * sewn.x * (1 - sewn.y);
        colour = mix(colour, linear(float3(0.400, 0.205, 0.255)) * (0.9 + 0.2 * noise(q * 400)), sewn.y);
        colour = mix(colour, linear(float3(0.105, 0.038, 0.062)), 0.78 * stamped);

        float rough = 0.44 - 0.14 * g.dome + 0.08 * clouds(q * 3.5, 3) + 0.08 * g.wrinkle - 0.16 * stamped;
        rough = mix(rough, 0.46, sewn.y);
        // L'or de la marque, `#CDBE83`, posé à la feuille : un peu usé sur le grain.
        float3 foil = linear(float3(0.804, 0.745, 0.514)) * (0.90 + 0.16 * noise(q * 90));
        float leaf = gilded * (0.90 + 0.10 * smoothstep(-0.6, 0.1, noise(q * 170)));
        colour = mix(colour, foil, leaf);
        rough = mix(rough, 0.26 + 0.12 * noise(q * 140), leaf);

        store(pixel.y * s.width + pixel.x, colour, normal, rough, leaf,
              colours, normals, roughness, metallic);
    }

    // Les feuillets vus par la tranche : des stries fines en travers de
    // l'épaisseur, et le sillon qui sépare deux cahiers.
    static float gathering(float x) {
        float near = abs(fract(x / 0.047) - 0.5) * 2;
        return smoothstep(0.80, 1.0, near);
    }

    static float leaves(constant Settings &s, float2 p) {
        float x = p.x + 0.0026 * noise(float3(p.y * 2.6, p.x * 1.5, 7));
        return 0.50 * noise(float3(x * 250, p.y * 0.7, 1)) + 0.30 * noise(float3(x * 95, p.y * 1.4, 2))
             - 0.75 * gathering(x);
    }

    kernel void gilt(constant Settings &s [[buffer(0)]],
                     device uchar4 *colours [[buffer(3)]],
                     device uchar4 *normals [[buffer(4)]],
                     device uchar *roughness [[buffer(5)]],
                     device uchar *metallic [[buffer(6)]],
                     uint2 pixel [[thread_position_in_grid]]) {
        float2 p = place(s, int2(pixel));
        float du = s.worldWidth / float(s.width);
        float here = leaves(s, p);
        float slope = (leaves(s, p + float2(du, 0)) - leaves(s, p - float2(du, 0))) / (2 * du);
        float3 normal = normalize(float3(-0.0012 * slope, 0, 1));

        float3 q = float3(p, s.seed);
        // La même feuille d'or qu'au dos, à peine nuancée d'un cahier à l'autre.
        float3 colour = linear(float3(0.804, 0.730, 0.490));
        colour = mix(colour, linear(float3(0.700, 0.590, 0.350)), smoothstep(-0.25, 0.45, clouds(q * float3(9, 0.6, 1), 3)) * 0.6);
        colour *= 0.94 + 0.13 * here - 0.16 * gathering(p.x);
        float rough = 0.27 + 0.06 * clouds(q * 5, 3) - 0.07 * here;

        store(pixel.y * s.width + pixel.x, colour, normal, rough, 1,
              colours, normals, roughness, metallic);
    }
    """#
}
