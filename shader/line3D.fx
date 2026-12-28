float3x3 shapeConfig = {
	float3(0, 0, 0),	//Start Pos
	float3(0, 0, 0),	//End Pos
	float3(0, 0, 0),	//Radius
};
float4x4 gProjectionMainScene : PROJECTION_MAIN_SCENE;
float4x4 gViewMainScene : VIEW_MAIN_SCENE;
#define PI 3.1415926535897932384626433832795
#define PI2 6.283185307179586476925286766559

struct VSInput{
    float3 Position : POSITION0;
    float2 TexCoord : TEXCOORD0;
    float4 Diffuse : COLOR0;
};

struct PSInput{
    float4 Position : POSITION0;
    float2 TexCoord : TEXCOORD0;
    float4 Diffuse : COLOR0;
};

float3 findRotation3D(float3 sPos, float3 ePos) {
	float3 dPos = ePos-sPos;
	float3 rot = float3(atan2(dPos.z,length(dPos.xy)),0,-atan2(dPos.x,dPos.y));
	return rot;
}

float4x4 createWorldMatrix(float3 pos, float3 rot){
    float3 cRot, sRot;
    sincos(rot, sRot, cRot);
	float4x4 eleMatrix = float4x4(
        cRot.z * cRot.y - sRot.z * sRot.x * sRot.y, cRot.y * sRot.z + cRot.z * sRot.x * sRot.y, -cRot.x * sRot.y, 0,
        -cRot.x * sRot.z, cRot.z * cRot.x, sRot.x, 0,
        cRot.z * sRot.y + cRot.y * sRot.z * sRot.x, sRot.z * sRot.y - cRot.z * cRot.y * sRot.x, cRot.x * cRot.y, 0,
		pos.x, pos.y, pos.z, 1
	);
    return eleMatrix;
}

float3 getCylinderPosition(float3 inPosition){
    float3 outPosition = inPosition;
    outPosition.z = cos(inPosition.y*PI2);
    outPosition.y = sin(inPosition.y*PI2);
    return outPosition;
}

PSInput VertexShaderFunction(VSInput VS){
    PSInput PS = (PSInput)0;
    VS.Position.xyz = float3(-0.5+VS.TexCoord.xy, 0);
    float3 resultPos = getCylinderPosition(VS.Position.xyz);
	float3 startPos = shapeConfig[0];
	float3 endPos = shapeConfig[1];
	float3 radius = shapeConfig[2];
	resultPos.yz *= radius.x*0.00665;
	resultPos.x *= length(endPos-startPos);
    VS.Position.xyz = resultPos.zyx;
	float3 rot = findRotation3D(startPos,endPos);
	rot.x += PI/2;
    float4x4 sWorld = createWorldMatrix((endPos+startPos)/2,rot);
	PS.Position = mul(mul(mul(float4(VS.Position,1),sWorld),gViewMainScene),gProjectionMainScene);
    PS.TexCoord = VS.TexCoord;
    PS.Diffuse = VS.Diffuse;
    return PS;
}

float4 PixelShaderFunction(PSInput PS) : COLOR0{
    return PS.Diffuse;
}

technique dxDrawImage4D_cylinder_ap{
  pass P0{
    ZEnable = true;
    ZFunc = LessEqual;
    ZWriteEnable = true;
    CullMode = 3;
    ShadeMode = Gouraud;
    AlphaBlendEnable = true;
    SrcBlend = SrcAlpha;
    DestBlend = 6;
    AlphaTestEnable = true;
    AlphaRef = 1;
    AlphaFunc = GreaterEqual;
    Lighting = false;
    FogEnable = false;
    VertexShader = compile vs_2_0 VertexShaderFunction();
    PixelShader  = compile ps_2_0 PixelShaderFunction();
  }
}
