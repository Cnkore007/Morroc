// Mac replacement for "Base/ModelObjectAlpha": pure HLSLPROGRAM with explicit
// UnityPerDraw and UnityPerMaterial cbuffers so URP BatchRendererGroup /
// SRP Batcher accepts trees, bushes, and plants without cbuffer warnings.
Shader "Base/ModelObjectAlpha"
{
    Properties
    {
        _MainTex ("Texture", 2D) = "white" {}
        _Color ("Tint", Color) = (1,1,1,1)
        _Cutoff ("Alpha Cutoff", Range(0,1)) = 0.5
        _LocalindIntensity ("Local Wind Intensity", Range(0, 1)) = 1
    }
    SubShader
    {
        Tags { "Queue"="AlphaTest" "RenderPipeline"="UniversalPipeline" "RenderType"="TransparentCutout" "IgnoreProjector"="True" }
        LOD 200
        Pass
        {
            Name "ForwardLit"
            Cull Off
            ZWrite On

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fog
            #pragma multi_compile _ _WIND_ON

            Texture2D _MainTex;
            SamplerState sampler_MainTex;

            float4x4 unity_MatrixVP;
            float4 unity_FogParams;
            float4 unity_FogColor;
            float4 _Time;
            float4 _GlobalWindParams;
            float _WaveFactor;

            cbuffer UnityPerDraw
            {
                float4x4 unity_ObjectToWorld;
                float4x4 unity_WorldToObject;
                float4 unity_LODFade;
                float4 unity_WorldTransformParams;
            };

            cbuffer UnityPerMaterial
            {
                float4 _MainTex_ST;
                float4 _Color;
                float _Cutoff;
                float _LocalindIntensity;
            };

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                float4 color : COLOR;
                float2 uv : TEXCOORD0;
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                float2 uv : TEXCOORD0;
                float4 color : COLOR;
                float fogCoord : TEXCOORD1;
            };

            v2f vert(appdata v)
            {
                v2f o;
                float4 worldPos = mul(unity_ObjectToWorld, float4(v.vertex.xyz, 1.0));
                #if defined(_WIND_ON)
                if (_WaveFactor > 1e-4 && dot(_GlobalWindParams.xz, _GlobalWindParams.xz) > 1e-4)
                {
                    float weight = v.color.a * _LocalindIntensity;
                    float2 windDir = normalize(_GlobalWindParams.xz);
                    float t = _Time.x * _GlobalWindParams.y * -0.1;
                    float2 uv1 = worldPos.xz * 0.1 - windDir * t + 0.5;
                    float2 tri1 = abs(frac(uv1) * 2.0 - 1.0);
                    tri1 = tri1 * tri1 * (3.0 - 2.0 * tri1);
                    float3 uv2 = (worldPos.xyz * 0.5 + 0.4) * t + 0.5;
                    float3 tri2 = abs(frac(uv2) * 2.0 - 1.0);
                    tri2 = tri2 * tri2 * (3.0 - 2.0 * tri2);
                    float phase = length(tri2) + dot(-windDir, tri1);
                    float amp = _GlobalWindParams.w * _WaveFactor * 0.02 * phase * weight;
                    float2 perp = float2(-windDir.y, windDir.x);
                    worldPos.xz += perp * (sin(amp) * 10.0) + windDir * ((cos(amp) - 1.0) * 10.0);
                }
                #endif
                o.pos = mul(unity_MatrixVP, worldPos);
                o.uv = v.uv * _MainTex_ST.xy + _MainTex_ST.zw;
                o.color = v.color * _Color;
                o.fogCoord = o.pos.z;
                return o;
            }

            float4 frag(v2f i) : SV_Target
            {
                float4 col = _MainTex.Sample(sampler_MainTex, i.uv) * i.color;
                clip(col.a - _Cutoff);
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
