// Mac Metal reconstruction of ROMeta/3DCharacter/UV2Outline (b27aef35c2b67c45.bundle).
Shader "ROMeta/3DCharacter/UV2Outline"
{
    Properties
    {
        _OutlineColor ("Outline Color", Color) = (0.1, 0.08, 0.08, 1)
        _Outline ("Outline Width", Range(0, 1)) = 0.02
        _UniformWidth ("Uniform Width", Range(0, 1)) = 0.5
        _Alpha ("Alpha", Range(0, 1)) = 1
    }
    SubShader
    {
        Tags { "Queue"="Geometry" "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" }
        Pass
        {
            Cull Front
            ZWrite On
            ZTest LEqual
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            fixed4 _OutlineColor; float _Outline; float _Alpha;
            float4 vert(float4 vertex : POSITION, float3 normal : NORMAL) : SV_POSITION
            {
                return UnityObjectToClipPos(vertex + float4(normalize(normal) * (_Outline * 0.02), 0));
            }
            fixed4 frag() : SV_Target { return fixed4(_OutlineColor.rgb, _OutlineColor.a * _Alpha); }
            ENDCG
        }
    }
    FallBack Off
}
