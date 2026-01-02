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
    
    // LOGIC:
    // 1. Swap Axes for Portrait (nX -> Y).
    float x = nY - 0.5;
    float y = (1.0 - nX) - 0.5;

    // 2. Scale
    // FIX: Remove the "0.75" factor.
    // By scaling x and y equally (2.0), we ensure square pixels (no squishing).
    // The Projection Matrix (calculated in Renderer) will handle the Aspect Fill
    // by cropping the edges naturally if the screen shape differs from the sensor shape.
    x *= 2.0;
    y *= 2.0;

    constexpr sampler s(address::clamp_to_edge, filter::nearest);
    float depth = depthTexture.sample(s, out.texCoord, level(0)).r;
    float4 positionLocal = float4(x, y, -depth, 1.0);
    out.position = uniforms.viewProjectionMatrix * positionLocal;
    out.pointSize = 4.0;
    out.depthVal = depth;
    
    return out;
}

fragment float4 fragmentShader(VertexOut in [[stage_in]]) {
    float depth = in.depthVal;
    
    if (depth <= 0.0 || depth > 2.0) {
        discard_fragment();
    }
    
    float intensity = 1.0 - (depth / 2.0);
    intensity = max(intensity, 0.1);
    
    return float4(0.0, intensity, intensity, 1.0);
}
