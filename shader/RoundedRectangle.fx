float4 color = float4(1, 1, 1, 1); // 白色
float2 rectSize = float2(0.3, 0.2); // 矩形宽高
float4 cornerRadius = float4(0.1, 0.1, 0.1, 0.1); // 圆角半径
float borderSoft = 0.02; // 边框柔化

float sdRoundedBox(float2 p, float2 b, float4 r) {
    float horzCenter = (r.x+(1-r.y));
    r.xy = (p.x > 0.0) ? r.xy : r.zw;
    r.x = (p.y > 0.0) ? r.x : r.y;
    float2 q = abs(p) - b + r.x;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r.x;
}

float4 RoundedBoxShader(float2 tex : TEXCOORD0) : COLOR0 {
    float4 result = color;
    float2 center = float2(0.5, 0.5); // 中心点
    float2 p = tex - center;

    // 计算圆角矩形的距离场
    float d = sdRoundedBox(p, rectSize, cornerRadius);

    // 使用 smoothstep 来创建平滑的过渡
    float alpha = 1.0 - smoothstep(-borderSoft, borderSoft, d);
    // 设置颜色
    result.a *= alpha;

    return result;
}

technique RoundedBoxTech {
    pass P0 {
        SeparateAlphaBlendEnable = true;
        SrcBlendAlpha = One;
        DestBlendAlpha = InvSrcAlpha;
        PixelShader = compile ps_2_a RoundedBoxShader();
    }
}
