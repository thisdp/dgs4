// DGS4 separable Gaussian approximation: one direction per pass, the caller runs it twice, horizontal + vertical.
// parameters (dxSetShaderValue):
//   tex0       source texture
//   texelSize  1/width, 1/height
//   direction  1,0 (horizontal) or 0,1 (vertical)
//   radius     blur radius (pixels)

texture tex0;

float2 texelSize = float2(0.001953125, 0.001953125);
float2 direction = float2(1.0, 0.0);
float radius = 2.0;

sampler2D Sampler0 = sampler_state
{
    Texture = (tex0);
    AddressU = Clamp;
    AddressV = Clamp;
    MinFilter = Linear;
    MagFilter = Linear;
};

float4 BlurPS(float2 uv : TEXCOORD0) : COLOR0
{
    float4 sum = float4(0.0, 0.0, 0.0, 0.0);
    float wsum = 0.0;

    // 9-tap, weighted by distance from the center; 9 samples is safe under ps_2_a
    for (int i = -6; i <= 6; i++)
    {
        float fi = float(i);
        float w = 1.0 - abs(fi) / 7.0;
        float2 offset = direction * texelSize * (fi * radius / 6.0);
        sum += tex2D(Sampler0, uv + offset) * w;
        wsum += w;
    }

    return sum / wsum;
}

technique Blur
{
    pass P0
    {
        PixelShader = compile ps_2_a BlurPS();
    }
}
