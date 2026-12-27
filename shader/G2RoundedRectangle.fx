float4 color = float4(1, 1, 1, 1); // 白色
float2 center = float2(0.5,0.5); // 矩形宽高
float4 cornerRadius = float4(0.8, 0.2, 0.2, 0.1); // 圆角半径，可以超过中线
bool4 isRelative = bool4(true,true,true,true);
float borderSoft = 0.005; // 边框柔化

float sdRoundedBox(float2 p, float4 r, float ) {
    float4 rRlt = 

    // 根据 p 的坐标选择正确的圆角半径
    /*float radius = 
        ((p.x >= 0) && (p.y >= 0)) ? r.y : // 右上角
        ((p.x < 0) && (p.y >= 0)) ? r.w : // 左上角
        ((p.x >= 0) && (p.y < 0)) ? r.z : // 右下角
        r.x;                               // 左下角

    // 计算修正后的距离向量 q
    float2 q = abs(p) - 0.5f + radius;

    // 计算超出部分
    float2 mq = max(q, 0.0);

    // 计算距离
    return min(max(q.x, q.y), 0.0) + sqrt(pow(mq.x, 2) + pow(mq.y, 2)) - radius;*/
}

float4 RoundedBoxShader(float2 tex : TEXCOORD0) : COLOR0 {
	float2 tex_bk = tempTex;
	float2 dx = ddx(tempTex);
	float2 dy = ddy(tempTex);
	float2 dd = float2(length(float2(dx.x,dy.x)),length(float2(dx.y,dy.y)));
	float a = dd.x/dd.y;


    float4 result = color;
    float2 p = tex - center;

    // 计算圆角矩形的距离场
    float d = sdRoundedBox(p, cornerRadius);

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
