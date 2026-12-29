#include <metal_stdlib>
using namespace metal;
struct VOut { float4 position [[position]]; float2 uv; };
vertex VOut probeVertex(uint id [[vertex_id]]) {
    float2 p = float2((id << 1) & 2, id & 2);
    return { float4(p * 2 - 1, 0, 1), p };
}
fragment float4 probeFragment(VOut in [[stage_in]], constant float &time [[buffer(0)]], texture2d<float> noise [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, address::repeat);
    float3 c = 0;
    for (int i = 0; i < 40; i++) { c += noise.sample(smooth, in.uv * (1 + i * 0.1) + time).rgb * sin(in.uv.x * i + time); }
    return float4(c / 20, 1);
}
