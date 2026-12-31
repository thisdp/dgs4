float4 color = float4(1, 1, 1, 1); // white
float2 center = float2(0.5,0.5); // rectangle width/height
float4 cornerRadius = float4(0.8, 0.2, 0.2, 0.1); // corner radius, can exceed the center line
bool4 isRelative = bool4(true,true,true,true);
float borderSoft = 0.005; // border softening

float sdRoundedBox(float2 p, float4 r, float ) {
    float4 rRlt = 

    // pick the right corner radius from the coordinates of p
    /*float radius = 
        ((p.x >= 0) && (p.y >= 0)) ? r.y : // top right
        ((p.x < 0) && (p.y >= 0)) ? r.w : // top left
        ((p.x >= 0) && (p.y < 0)) ? r.z : // bottom right
        r.x;                               // bottom left

    // compute the corrected distance vector q
    float2 q = abs(p) - 0.5f + radius;

    // compute the out-of-bounds part
    float2 mq = max(q, 0.0);

    // compute the distance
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

    // compute the rounded-rectangle distance field
    float d = sdRoundedBox(p, cornerRadius);

    // use smoothstep for a smooth transition
    float alpha = 1.0 - smoothstep(-borderSoft, borderSoft, d);

    // set the color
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
