// Mac replacement for "Skybox/Cubemap" (built-in name; VFS copy has no
// Metal variant). Standard cubemap skybox preserving _Tex/_Tint/_Exposure.
Shader "Skybox/Cubemap"
{
    Properties
    {
        _Tint ("Tint Color", Color) = (.5, .5, .5, .5)
        _Exposure ("Exposure", Range(0, 8)) = 1.0
        _Rotation ("Rotation", Range(0, 360)) = 0
        [NoScaleOffset] _Tex ("Cubemap   (HDR)", Cube) = "grey" {}
    }
    SubShader
    {
        Tags { "Queue"="Background" "RenderType"="Background" "PreviewType"="Skybox" }
        Cull Off ZWrite Off
        Pass
        {
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            struct appdata { float4 vertex : POSITION; };
            struct v2f { float4 pos : SV_POSITION; float3 uv : TEXCOORD0; };
            samplerCUBE _Tex; fixed4 _Tint; half _Exposure; float _Rotation;
            float3 RotateAroundY(float3 v, float deg)
            {
                float rad = deg * 0.0174532925;
                float s = sin(rad), c = cos(rad);
                return float3(v.x * c - v.z * s, v.y, v.x * s + v.z * c);
            }
            v2f vert(appdata v)
            {
                v2f o;
                o.pos = UnityObjectToClipPos(v.vertex);
                o.uv = RotateAroundY(v.vertex.xyz, _Rotation);
                return o;
            }
            fixed4 frag(v2f i) : SV_Target
            {
                fixed4 tex = texCUBE(_Tex, i.uv);
                fixed3 c = tex.rgb * _Tint.rgb * unity_ColorSpaceDouble.rgb;
                c *= _Exposure;
                return fixed4(c, 1);
            }
            ENDCG
        }
    }
    FallBack Off
}
