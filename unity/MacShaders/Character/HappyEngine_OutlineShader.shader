// Mac Metal reconstruction of HappyEngine/OutlineShader (b27aef35c2b67c45.bundle).
Shader "HappyEngine/OutlineShader"
{
    Properties { _OutlineDist ("Outline Distance", Range(0, 0.1)) = 0.01 }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" }
        Pass
        {
            Name "Outline"
            Cull Front
            ZWrite On
            ZTest LEqual
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            float _OutlineDist;
            float4 vert(float4 vertex : POSITION, float3 normal : NORMAL) : SV_POSITION
            {
                return UnityObjectToClipPos(vertex + float4(normalize(normal) * _OutlineDist, 0));
            }
            fixed4 frag() : SV_Target { return fixed4(0.1, 0.08, 0.08, 1.0); }
            ENDCG
        }
    }
    FallBack Off
}
