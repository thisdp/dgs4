// 诊断用：useTexture=1 时采样 tex0，否则输出纯色，用于区分
// "dxDrawImage(shader) 画不出来" 还是 "RT 不能作为 shader 纹理"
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
