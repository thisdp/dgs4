// diagnostic: with useTexture=1 sample tex0, otherwise output a solid color, to distinguish
// "dxDrawImage(shader) does not draw" vs "an RT cannot be a shader texture"
texture tex0;

float useTexture = 1.0;
float4 solidColor = float4(0.0, 0.0, 1.0, 1.0);

sampler2D Sampler0 = sampler_state
{
    Texture = (tex0);
    AddressU = Clamp;
    AddressV = Clamp;
    MinFilter = Linear;
    MagFilter = Linear;
};

float4 ProbePS(float2 uv : TEXCOORD0) : COLOR0
{
    if (useTexture > 0.5)
    {
        return tex2D(Sampler0, uv);
    }
    return solidColor;
}

technique Probe
{
    pass P0
    {
        PixelShader = compile ps_2_a ProbePS();
    }
}
