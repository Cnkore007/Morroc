// Mac Metal reconstruction of RO/Scene/LightDepthShader (b27aef35c2b67c45.bundle).
Shader "RO/Scene/LightDepthShader"
{
    SubShader
    {
        Tags { "IgnoreProjector"="True" "Queue"="Transparent" "RenderPipeline"="UniversalPipeline" "RenderType"="Transparent" }
        Pass
        {
            Cull Back ZWrite On ZTest LEqual
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            struct v2f { float4 pos : SV_POSITION; float z : TEXCOORD0; };
            v2f vert(float4 v : POSITION) { v2f o; o.pos = UnityObjectToClipPos(v); o.z = o.pos.z / max(o.pos.w, 1e-5); return o; }
            float4 frag(v2f i) : SV_Target { return float4(i.z, i.z, i.z, 1.0); }
            ENDCG
        }
    }
    FallBack Off
}
