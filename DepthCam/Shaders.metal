//
//  Shaders.metal
//  DepthCam
//
//  Created by Dani de Haard on 31/12/2025.
//

#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float width;
    float height;
    float4x4 viewProjectionMatrix;
};

struct VertexOut {
    float4 position [[position]];
    float  pointSize [[point_size]];
    float  depthVal;
    float2 texCoord;
};

vertex VertexOut vertexShader(uint vertexID [[vertex_id]],
                              texture2d<float> depthTexture [[texture(0)]],
                              constant Uniforms &uniforms [[buffer(1)]]) {
    
    VertexOut out;
    
    float gridX = float(vertexID % uint(uniforms.width));
    float gridY = float(vertexID / uint(uniforms.width));
    float nX = gridX / uniforms.width;
    float nY = gridY / uniforms.height;
    
    out.texCoord = float2(nX, nY);
    
    float x = nY - 0.5;
    float y = (1.0 - nX) - 0.5;
    
    constexpr sampler s(address::clamp_to_edge, filter::nearest);
    float depth = depthTexture.sample(s, out.texCoord, level(0)).r;

    // --- GEOMETRY FIXES ---
    
    // 1. UNSQUISH (Aspect Ratio)
    x *= (4.0 / 3.0);
    
    // 2. UNPROJECT (Perspective)
    // FIX: Reduced factor from 1.1 to 0.75.
    // Since we moved the camera closer in Renderer.swift, we need a smaller
    // spread factor to maintain realistic proportions (approx tan(37deg)).
    x *= depth * 0.75;
    y *= depth * 0.75;

    float4 positionLocal = float4(x, y, -depth, 1.0);
    out.position = uniforms.viewProjectionMatrix * positionLocal;
    out.pointSize = 4.0;
    out.depthVal = depth;
    
    return out;
}

fragment float4 fragmentShader(VertexOut in [[stage_in]]) {
    float depth = in.depthVal;
    
    if (depth <= 0.0 || depth > 3.0) {
        discard_fragment();
    }
    
    float intensity = 1.0 - (depth / 2.5);
    intensity = max(intensity, 0.1);
    
    return float4(0.0, intensity, intensity, 1.0);
}
