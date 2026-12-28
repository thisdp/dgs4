// 把 3D 面板的画布贴到世界里。画布里的颜色已经乘过透明度，先还原；再除掉场景的滤色，界面颜色才准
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
