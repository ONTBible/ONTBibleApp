/// Le cuir et l'or, calculés par le GPU : couleur, relief, poli et métal de
/// chaque point. Gardé en source : une bibliothèque Metal compilée demanderait
/// un bundle, que le script de rendu n'a pas.
enum BookShader {
    static let source = #"""
    #include <metal_stdlib>
    using namespace metal;

    struct Settings { uint width, height; float worldWidth, worldHeight, seed; };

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

    // Le grain du cuir : 0 au fond d'un pli, 1 au sommet d'un grain.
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
        return smoothstep(0.0, 0.45, second - first);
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
        float2 warped = p * 62 + 0.6 * float2(noise(q * 27), noise(q * 27 + 9));
        float stamped = soft(blind, s, at), gilded = soft(gold, s, at);
        float grain = 0.0016 * pebble(warped, s.seed) + 0.0004 * noise(q * 210) + 0.0030 * clouds(q * 2.6, 3);
        // Le fer écrase le grain là où il appuie.
        return grain * (1 - 0.8 * max(stamped, gilded)) - 0.0130 * stamped - 0.0030 * gilded;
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
        float3 colour = linear(float3(0.345, 0.092, 0.098));
        // Des veines étirées de haut en bas, comme au tampon.
        float cloud = clouds(q * float3(3.0, 0.9, 1), 4) + 0.35 * clouds(q * float3(11, 3.5, 1), 3);
        colour = mix(colour, linear(float3(0.240, 0.058, 0.070)), smoothstep(-0.05, 0.45, cloud) * 0.60);
        colour = mix(colour, linear(float3(0.400, 0.120, 0.110)), smoothstep(0.02, 0.45, -cloud) * 0.40);
        float2 warped = p * 62 + 0.6 * float2(noise(q * 27), noise(q * 27 + 9));
        colour *= 0.91 + 0.11 * pebble(warped, s.seed) + 0.03 * noise(q * 120);
        colour *= 1 - 0.55 * stamped;

        float rough = 0.40 + 0.08 * clouds(q * 4, 3) - 0.18 * stamped;
        float3 foil = linear(float3(0.870, 0.705, 0.405)) * (0.93 + 0.10 * noise(q * 90));
        colour = mix(colour, foil, gilded);
        rough = mix(rough, 0.27 + 0.08 * noise(q * 140), gilded);

        store(pixel.y * s.width + pixel.x, colour, normal, rough, gilded,
              colours, normals, roughness, metallic);
    }

    // Les feuillets vus par la tranche : des stries en travers de l'épaisseur,
    // qui ondulent à peine le long du bord.
    static float leaves(constant Settings &s, float2 p) {
        float wave = 0.0035 * noise(float3(p.y * 3.2, p.x * 2, 7));
        float x = p.x + wave;
        return 0.55 * noise(float3(x * 420, p.y * 1.5, 1)) + 0.30 * noise(float3(x * 150, p.y * 4, 2))
             + 0.15 * noise(float3(x * 45, p.y * 2, 3));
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
        float3 normal = normalize(float3(-0.0011 * slope, 0, 1));

        float3 q = float3(p, s.seed);
        float3 colour = linear(float3(0.845, 0.685, 0.400));
        colour = mix(colour, linear(float3(0.700, 0.520, 0.270)), smoothstep(-0.1, 0.4, clouds(q * 3, 4)));
        colour *= 0.90 + 0.20 * here;
        float rough = 0.34 + 0.10 * clouds(q * 9, 3) - 0.08 * here;

        store(pixel.y * s.width + pixel.x, colour, normal, rough, 1,
              colours, normals, roughness, metallic);
    }
    """#
}
