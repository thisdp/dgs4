// Paste the 3D panel's canvas into the world. Canvas colors already have alpha multiplied in, so undo that first; then remove the scene's color filter so the UI colors are accurate
float3 colorFilter = float3(1, 1, 1);
texture sourceTexture;

sampler2D Canvas = sampler_state {
    Texture = sourceTexture;
    MipFilter = Linear;
    MinFilter = Linear;
    MagFilter = Linear;
    AddressU = Mirror;
    AddressV = Mirror;
};

float4 main(float4 tint : COLOR0, float2 uv : TEXCOORD0) : COLOR0 {
    float4 color = tex2D(Canvas, uv);
    color.rgb /= max(color.a, 0.004) * colorFilter;
    return color * tint;
}

technique surface3D {
    pass P0 { PixelShader = compile ps_2_0 main(); }
}
