// DGS4 可分离高斯近似：一 pass 一个方向，调用方做横+纵两次。
// 参数（dxSetShaderValue）：
//   tex0       源纹理
//   texelSize  1/宽, 1/高
//   direction  1,0（横向） 或 0,1（纵向）
//   radius     模糊半径（像素）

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

    // 9-tap，按与中心距离加权；ps_2_a 下 9 次采样是安全的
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
