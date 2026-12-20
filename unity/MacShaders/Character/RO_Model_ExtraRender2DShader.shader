// Mac Metal reconstruction of RO/Model/ExtraRender2DShader (b27aef35c2b67c45.bundle).
Shader "RO/Model/ExtraRender2DShader"
{
    SubShader
    {
        Tags { "Queue"="AlphaTest" "RenderPipeline"="UniversalPipeline" "RenderType"="AlphaTest" }
        Pass
        {
            Cull Back ZWrite On ZTest LEqual
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            float4 vert(float4 v : POSITION) : SV_POSITION { return UnityObjectToClipPos(v); }
            fixed4 frag() : SV_Target { return fixed4(1, 1, 1, 1); }
            ENDCG
        }
    }
    FallBack Off
}
