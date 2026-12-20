// Mac Metal reconstruction of Hidden/Universal Render Pipeline/Debug/DebugReplacement.
Shader "Hidden/Universal Render Pipeline/Debug/DebugReplacement"
{
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" "IgnoreProjector"="True" }
        Pass
        {
            Name "Vertex Attributes"
            Tags { "LightMode"="UniversalForward" }
            Cull Back ZWrite On ZTest LEqual
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            struct v2f { float4 pos : SV_POSITION; float3 n : TEXCOORD0; };
            v2f vert(appdata_base v) { v2f o; o.pos = UnityObjectToClipPos(v.vertex); o.n = UnityObjectToWorldNormal(v.normal) * 0.5 + 0.5; return o; }
            float4 frag(v2f i) : SV_Target { return float4(i.n, 1.0); }
            ENDCG
        }
    }
    FallBack Off
}
