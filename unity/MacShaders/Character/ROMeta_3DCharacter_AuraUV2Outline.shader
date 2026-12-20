// Mac Metal reconstruction of ROMeta/3DCharacter/AuraUV2Outline (b27aef35c2b67c45.bundle).
Shader "ROMeta/3DCharacter/AuraUV2Outline"
{
    Properties
    {
        _OutlineColor ("Outline Color", Color) = (1, 1, 1, 1)
        _Outline ("Outline Width", Range(0, 1)) = 0.02
        _UniformWidth ("Uniform Width", Range(0, 1)) = 0.5
        _Use_Shear ("Use Shear", Float) = 0
        _Clip ("Clip", Range(0, 1)) = 0.5
    }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" }
        Pass
        {
            Name "AuraOutline"
            Cull Front ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            fixed4 _OutlineColor; float _Outline;
            float4 vert(float4 vertex : POSITION, float3 normal : NORMAL) : SV_POSITION
            {
                return UnityObjectToClipPos(vertex + float4(normalize(normal) * (_Outline * 0.03), 0));
            }
            fixed4 frag() : SV_Target { return _OutlineColor; }
            ENDCG
        }
        Pass
        {
            Cull Front ZWrite On ZTest Always
            Blend SrcAlpha OneMinusSrcAlpha
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            fixed4 _OutlineColor; float _Outline;
            float4 vert(float4 vertex : POSITION, float3 normal : NORMAL) : SV_POSITION
            {
                return UnityObjectToClipPos(vertex + float4(normalize(normal) * (_Outline * 0.02), 0));
            }
            fixed4 frag() : SV_Target { return _OutlineColor; }
            ENDCG
        }
    }
    FallBack Off
}
