// DGS4 text-shadow blur: alpha-only, bilinear paired taps, levels [4, 6, 8, 10, 12, 14].
texture screenSource;
float tapStep = 1.0f;     // radius = level * scale * tapStep
float alphaGain = 1.0f;   // per-pass alpha gain (H and V each apply it)

sampler2D Sampler0 = sampler_state
{
    Texture = (screenSource);
    AddressU = Mirror;
    AddressV = Mirror;
    MinFilter = Linear;
    MagFilter = Linear;
};

float4 BlurFunction(float2 tex : TEXCOORD0) : COLOR0
{
    float2 dx = ddx(tex);
    float2 dy = ddy(tex);
    float2 dd = float2(length(float2(dx.x, dy.x)), length(float2(dx.y, dy.y)));
    float2 uv = tex;
    float alpha = 0.0;

#ifdef MACRO_IsHorizontal
    float2 dir = float2(dd.x, 0.0);
#else
    float2 dir = float2(0.0, dd.y);
#endif

#if MACRO_Level == 4
    alpha = 0.25000000 * tex2D(Sampler0, uv).a;
    alpha += 0.31250000 * tex2D(Sampler0, uv + dir * 1.40000000 * tapStep).a;
    alpha += 0.31250000 * tex2D(Sampler0, uv - dir * 1.40000000 * tapStep).a;
    alpha += 0.06250000 * tex2D(Sampler0, uv + dir * 3.00000000 * tapStep).a;
    alpha += 0.06250000 * tex2D(Sampler0, uv - dir * 3.00000000 * tapStep).a;
#endif
#if MACRO_Level == 6
    alpha = 0.16666667 * tex2D(Sampler0, uv).a;
    alpha += 0.25000000 * tex2D(Sampler0, uv + dir * 1.44444444 * tapStep).a;
    alpha += 0.25000000 * tex2D(Sampler0, uv - dir * 1.44444444 * tapStep).a;
    alpha += 0.13888889 * tex2D(Sampler0, uv + dir * 3.40000000 * tapStep).a;
    alpha += 0.13888889 * tex2D(Sampler0, uv - dir * 3.40000000 * tapStep).a;
    alpha += 0.02777778 * tex2D(Sampler0, uv + dir * 5.00000000 * tapStep).a;
    alpha += 0.02777778 * tex2D(Sampler0, uv - dir * 5.00000000 * tapStep).a;
#endif
#if MACRO_Level == 8
    alpha = 0.12500000 * tex2D(Sampler0, uv).a;
    alpha += 0.20312500 * tex2D(Sampler0, uv + dir * 1.46153846 * tapStep).a;
    alpha += 0.20312500 * tex2D(Sampler0, uv - dir * 1.46153846 * tapStep).a;
    alpha += 0.14062500 * tex2D(Sampler0, uv + dir * 3.44444444 * tapStep).a;
    alpha += 0.14062500 * tex2D(Sampler0, uv - dir * 3.44444444 * tapStep).a;
    alpha += 0.07812500 * tex2D(Sampler0, uv + dir * 5.40000000 * tapStep).a;
    alpha += 0.07812500 * tex2D(Sampler0, uv - dir * 5.40000000 * tapStep).a;
    alpha += 0.01562500 * tex2D(Sampler0, uv + dir * 7.00000000 * tapStep).a;
    alpha += 0.01562500 * tex2D(Sampler0, uv - dir * 7.00000000 * tapStep).a;
#endif
#if MACRO_Level == 10
    alpha = 0.10000000 * tex2D(Sampler0, uv).a;
    alpha += 0.17000000 * tex2D(Sampler0, uv + dir * 1.47058824 * tapStep).a;
    alpha += 0.17000000 * tex2D(Sampler0, uv - dir * 1.47058824 * tapStep).a;
    alpha += 0.13000000 * tex2D(Sampler0, uv + dir * 3.46153846 * tapStep).a;
    alpha += 0.13000000 * tex2D(Sampler0, uv - dir * 3.46153846 * tapStep).a;
    alpha += 0.09000000 * tex2D(Sampler0, uv + dir * 5.44444444 * tapStep).a;
    alpha += 0.09000000 * tex2D(Sampler0, uv - dir * 5.44444444 * tapStep).a;
    alpha += 0.05000000 * tex2D(Sampler0, uv + dir * 7.40000000 * tapStep).a;
    alpha += 0.05000000 * tex2D(Sampler0, uv - dir * 7.40000000 * tapStep).a;
    alpha += 0.01000000 * tex2D(Sampler0, uv + dir * 9.00000000 * tapStep).a;
    alpha += 0.01000000 * tex2D(Sampler0, uv - dir * 9.00000000 * tapStep).a;
#endif
#if MACRO_Level == 12
    alpha = 0.08333333 * tex2D(Sampler0, uv).a;
    alpha += 0.14583333 * tex2D(Sampler0, uv + dir * 1.47619048 * tapStep).a;
    alpha += 0.14583333 * tex2D(Sampler0, uv - dir * 1.47619048 * tapStep).a;
    alpha += 0.11805556 * tex2D(Sampler0, uv + dir * 3.47058824 * tapStep).a;
    alpha += 0.11805556 * tex2D(Sampler0, uv - dir * 3.47058824 * tapStep).a;
    alpha += 0.09027778 * tex2D(Sampler0, uv + dir * 5.46153846 * tapStep).a;
    alpha += 0.09027778 * tex2D(Sampler0, uv - dir * 5.46153846 * tapStep).a;
    alpha += 0.06250000 * tex2D(Sampler0, uv + dir * 7.44444444 * tapStep).a;
    alpha += 0.06250000 * tex2D(Sampler0, uv - dir * 7.44444444 * tapStep).a;
    alpha += 0.03472222 * tex2D(Sampler0, uv + dir * 9.40000000 * tapStep).a;
    alpha += 0.03472222 * tex2D(Sampler0, uv - dir * 9.40000000 * tapStep).a;
    alpha += 0.00694444 * tex2D(Sampler0, uv + dir * 11.00000000 * tapStep).a;
    alpha += 0.00694444 * tex2D(Sampler0, uv - dir * 11.00000000 * tapStep).a;
#endif
#if MACRO_Level == 14
    alpha = 0.07142857 * tex2D(Sampler0, uv).a;
    alpha += 0.12755102 * tex2D(Sampler0, uv + dir * 1.48000000 * tapStep).a;
    alpha += 0.12755102 * tex2D(Sampler0, uv - dir * 1.48000000 * tapStep).a;
    alpha += 0.10714286 * tex2D(Sampler0, uv + dir * 3.47619048 * tapStep).a;
    alpha += 0.10714286 * tex2D(Sampler0, uv - dir * 3.47619048 * tapStep).a;
    alpha += 0.08673469 * tex2D(Sampler0, uv + dir * 5.47058824 * tapStep).a;
    alpha += 0.08673469 * tex2D(Sampler0, uv - dir * 5.47058824 * tapStep).a;
    alpha += 0.06632653 * tex2D(Sampler0, uv + dir * 7.46153846 * tapStep).a;
    alpha += 0.06632653 * tex2D(Sampler0, uv - dir * 7.46153846 * tapStep).a;
    alpha += 0.04591837 * tex2D(Sampler0, uv + dir * 9.44444444 * tapStep).a;
    alpha += 0.04591837 * tex2D(Sampler0, uv - dir * 9.44444444 * tapStep).a;
    alpha += 0.02551020 * tex2D(Sampler0, uv + dir * 11.40000000 * tapStep).a;
    alpha += 0.02551020 * tex2D(Sampler0, uv - dir * 11.40000000 * tapStep).a;
    alpha += 0.00510204 * tex2D(Sampler0, uv + dir * 13.00000000 * tapStep).a;
    alpha += 0.00510204 * tex2D(Sampler0, uv - dir * 13.00000000 * tapStep).a;
#endif

    // soft-knee compensation: preserve the gradient so a hard clamp does not produce rectangular color blocks
    alpha = 1.0 - exp(-alpha * alphaGain);
    return float4(1.0, 1.0, 1.0, alpha);
}

technique fxBlur
{
    pass P0
    {
        PixelShader = compile ps_2_a BlurFunction();
    }
}
