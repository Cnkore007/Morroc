// Mac Metal reconstruction of Base/ModelTree_Grow (b27aef35c2b67c45.bundle).
// Reads official _Main_Tex / _Main_Col / _Dissolve / _AO_Intensity slots.
Shader "Base/ModelTree_Grow"
{
    Properties
    {
        _Control ("Control", Range(0,1)) = 1
        _Dissolve ("Dissolve", Range(0,1)) = 0
        _LeafDelay ("Leaf Delay", Range(0,1)) = 0
        _Main_Col ("Main Color", Color) = (1,1,1,1)
        _Main_Tex ("Main Tex", 2D) = "white" {}
        _Mix_Texture ("Mix Texture", 2D) = "white" {}
        _AO_Intensity ("AO Intensity", Range(0,2)) = 1
        _Normal_Intensity ("Normal Intensity", Range(0,2)) = 1
        _Translucent_Col ("Translucent Color", Color) = (1,1,1,1)
        _range ("Range", Float) = 1
        _Pos ("Pos", Vector) = (0,0,0,0)
        _Outline_Col ("Outline Color", Color) = (0,0,0,1)
        _Fresnel_Col ("Fresnel Color", Color) = (1,1,1,1)
        _Fresnel_Width ("Fresnel Width", Range(0,1)) = 0.5
        _WPO_Intenisty_Min ("WPO Min", Float) = 0
        _WPO_Intenisty_Max ("WPO Max", Float) = 0
    }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        LOD 200
        Pass
        {
            Cull Off
            ZWrite On
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fog

            Texture2D _Main_Tex;
            SamplerState sampler_Main_Tex;

            float4x4 unity_MatrixVP;
            float4 unity_FogParams;
            float4 unity_FogColor;

            cbuffer UnityPerDraw
            {
                float4x4 unity_ObjectToWorld;
                float4x4 unity_WorldToObject;
                float4 unity_LODFade;
                float4 unity_WorldTransformParams;
            };

            cbuffer UnityPerMaterial
            {
                float4 _Main_Tex_ST;
                float4 _Main_Col;
                float _Dissolve;
                float _AO_Intensity;
            };

            struct appdata { float4 vertex : POSITION; float3 normal : NORMAL; float2 uv : TEXCOORD0; };
            struct v2f { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; float3 normalWS : TEXCOORD1; float fogCoord : TEXCOORD2; };

            v2f vert(appdata v)
            {
                v2f o;
                float4 wp = mul(unity_ObjectToWorld, float4(v.vertex.xyz, 1.0));
                o.pos = mul(unity_MatrixVP, wp);
                o.uv = v.uv * _Main_Tex_ST.xy + _Main_Tex_ST.zw;
                o.normalWS = mul(v.normal, (float3x3)unity_WorldToObject);
                o.fogCoord = o.pos.z;
                return o;
            }

            float4 frag(v2f i) : SV_Target
            {
                float4 col = _Main_Tex.Sample(sampler_Main_Tex, i.uv) * _Main_Col;
                clip(col.a - max(_Dissolve, 0.01));
                float3 n = normalize(i.normalWS + float3(0, 1e-5, 0));
                float ndl = dot(n, normalize(float3(0.4, 0.8, 0.45))) * 0.5 + 0.5;
                col.rgb *= 0.55 + 0.45 * ndl;
                #if defined(FOG_LINEAR) || defined(FOG_EXP) || defined(FOG_EXP2)
                float fogFactor = saturate(i.fogCoord * unity_FogParams.z + unity_FogParams.w);
                col.rgb = lerp(unity_FogColor.rgb, col.rgb, fogFactor);
                #endif
                return col;
            }
            ENDHLSL
        }
    }
    FallBack Off
}
