// Reconstructed for macOS Metal from official metadata and DXBC (Base/ModelGrassMesh,
// b27aef35c2b67c45.bundle) + GrassRenderer.cs. Implements:
// - _CUSTOM_GRASS_ON procedural instancing via GrassVisibilityBuffer + _GrassDataTexture
// - LIGHTMAP_ON sampling (unity_Lightmap / unity_ShadowMask + _HighResLightmap / _HighResUVRect)
// - _GRASS_BLEND_ON snow/ground blend (_SnowGrassBlend)
// - _WIND_ON grass tip sway (official Base/ModelObjectAlpha _GlobalWindParams/_WaveFactor formula,
//   anchored at grass base; note official Base/ModelGrassMesh DXBC has no _WIND_ON variant,
//   so this honors _WIND_ON keywords serialized on grass materials with safe defaults)
// - cutout alpha test, emission toggle, main light + SH ambient, and fog.
Shader "Base/ModelGrassMesh"
{
    Properties
    {
        _DECAL ("Use Decal", Float) = 0
        _LocalindIntensity ("Local Wind Intensity", Range(0, 1)) = 1
        _MainTex ("Texture", 2D) = "white" {}
        [HDR] _Color ("Color", Color) = (1, 1, 1, 1)
        _Emission ("Use Emission", Float) = 0
        _EmissionMap ("Emission Map", 2D) = "black" {}
        _EmissionPower ("Emission Power", Float) = 1
        [Enum(UnityEngine.Rendering.CullMode)] _Cull ("Cull Mode", Float) = 0
        _Cutoff ("Alpha Cutoff", Range(0, 1)) = 0.5
        _OCCLUDE_FADEHALF ("Occlude Fade Half", Float) = 0
        _Occlude_FadeHalf_Intansity ("Occlude Fade Half Intensity", Float) = 1
        _CorrectObjectDarkFaceColor ("Dark Face Color", Color) = (1, 1, 1, 1)
        _CorrectSceneColorValue ("Saturation Adjust", Range(0, 1)) = 0
        _CustomLightmap ("CustomLightmap", 2D) = "black" {}
        _CustomShadowMask ("CustomShadowMask", 2D) = "white" {}
        [HideInInspector] _TerrainXY ("TerrainXY", Vector) = (0, 0, 0, 0)
        [HideInInspector] _LmST ("LmST", Vector) = (0, 0, 0, 0)
        _CUSTOM_GRASS ("Custom Grass", Float) = 0
        _GRASS_BLEND ("Grass Blend", Float) = 0
        [HideInInspector] _HighResLightmap ("HighRes Lightmap", 2D) = "white" {}
        [HideInInspector] _HighResShadowmask ("HighRes Shadowmask", 2D) = "white" {}
        [HideInInspector] _HighResUVRect ("HighRes UV Rect", Vector) = (0, 0, 0, 0)
        [HideInInspector] _HighResLightmapST ("HighRes Lightmap ST", Vector) = (1, 1, 0, 0)
    }
    SubShader
    {
        Tags
        {
            "Queue"="AlphaTest"
            "RenderPipeline"="UniversalPipeline"
            "IgnoreProjector"="True"
            "RenderType"="TransparentCutout"
            "DisableBatching"="true"
        }
        LOD 100
        Pass
        {
            Name "ForwardLit"
            Cull [_Cull]
            ZWrite On
            ZTest LEqual

            CGPROGRAM
            #pragma target 4.5
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fog
            #pragma multi_compile _ _CUSTOM_GRASS_ON
            #pragma multi_compile _ LIGHTMAP_ON
            #pragma multi_compile _ _WIND_ON
            #pragma multi_compile _ _GRASS_BLEND_ON
            #include "UnityCG.cginc"

            sampler2D _MainTex; float4 _MainTex_ST;
            sampler2D _EmissionMap;
            sampler2D _CustomLightmap; float4 _CustomLightmap_TexelSize;
            sampler2D _CustomShadowMask;
            sampler2D _HighResLightmap; float4 _HighResLightmap_TexelSize;
            sampler2D _HighResShadowmask;
            float4 _HighResUVRect;
            float4 _HighResLightmapST;
            float4 _TerrainXY;
            float4 _LmST;
            float4 _Color;
            float _Cutoff;
            float _Emission;
            float _EmissionPower;
            float _LocalindIntensity;
            float _GRASS_BLEND;
            float _SnowGrassBlend;
            float4 _SnowGrassColor;
            float4 _GlobalWindParams;
            float _WaveFactor;
            float _IndirectLightScale;
            float4 _MainLightPosition;
            float4 _MainLightColor;

            #if defined(LIGHTMAP_ON)
            float4 unity_Lightmap_TexelSize;
            float4 unity_ShadowMask_TexelSize;
            #endif

            #if defined(_CUSTOM_GRASS_ON)
            cbuffer GrassVisibilityBuffer
            {
                int4 _GrassVisibilityData[1024];
            };
            Texture2D<float4> _GrassDataTexture;
            float4 _GrassDataTexture_TexelSize;
            float _GrassVisibleOffset;
            #endif

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                float4 color : COLOR;
                float2 uv : TEXCOORD0;
                float2 uv1 : TEXCOORD1;
                uint instanceID : SV_InstanceID;
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                float2 uv : TEXCOORD0;
                float2 lmUV : TEXCOORD1;
                float3 normalWS : TEXCOORD2;
                float4 color : COLOR;
                UNITY_FOG_COORDS(3)
            };

            float3 ApplyGrassWind(float3 posWS, float weight)
            {
                if (weight <= 1e-4) return posWS;
                // Match Base/ModelObjectAlpha wind parameterization:
                // _GlobalWindParams = (dirX, speed, dirZ, strength), _WaveFactor = scene scale.
                bool hasGlobals = (dot(_GlobalWindParams.xz, _GlobalWindParams.xz) > 1e-4) && (_WaveFactor > 1e-4);
                float2 windDir = hasGlobals ? normalize(_GlobalWindParams.xz) : normalize(float2(0.85, 0.52));
                float windSpeed = hasGlobals ? _GlobalWindParams.y : 1.6;
                // Match Base/ModelObjectAlpha's 0.02-0.03 world-space scale (_GlobalWindParams.w ~ 5.0 -> ~0.15m tip sway).
                float windAmp = hasGlobals ? (_GlobalWindParams.w * _WaveFactor * 0.03) : 0.08;
                float t = _Time.y * windSpeed;
                float2 uv1 = posWS.xz * 0.12 - windDir * (t * 0.15) + 0.5;
                float2 tri1 = abs(frac(uv1) * 2.0 - 1.0);
                tri1 = tri1 * tri1 * (3.0 - 2.0 * tri1);
                float2 uv2 = (posWS.xz * 0.45 + 0.4) - windDir * (t * 0.25) + 0.5;
                float2 tri2 = abs(frac(uv2) * 2.0 - 1.0);
                tri2 = tri2 * tri2 * (3.0 - 2.0 * tri2);
                float gust = 0.35 + 0.65 * (0.5 * (tri1.x + tri1.y));
                float flutter = sin(t * 2.1 + dot(posWS.xz, float2(0.7, 0.5)) + tri2.x * 1.5);
                float2 swayXZ = windDir * (gust * 0.6 + flutter * 0.4) + float2(-windDir.y, windDir.x) * (flutter * 0.3);
                float mag = min(windAmp * weight, 0.25);
                posWS.xz += swayXZ * mag;
                posWS.y -= min(mag * mag * 0.35, 0.06);
                return posWS;
            }

            v2f vert(appdata v)
            {
                v2f o;
                o.uv = TRANSFORM_TEX(v.uv, _MainTex);
                float3 baseColor = _Color.rgb;
                float3 posWS;
                #if defined(_CUSTOM_GRASS_ON)
                int visIdx = clamp((int)round(_GrassVisibleOffset) + (int)v.instanceID, 0, 4095);
                int grassIdx = max(_GrassVisibilityData[visIdx >> 2][visIdx & 3], 0);
                uint texW = max((uint)round(_GrassDataTexture_TexelSize.z), 2u);
                uint halfW = max(texW >> 1, 1u);
                uint gx = (uint(grassIdx) % halfW) << 1;
                uint gy = (uint(grassIdx) / halfW) << 1;
                float4 r0 = _GrassDataTexture.Load(int3((int)gx,     (int)gy,     0));
                float4 r1 = _GrassDataTexture.Load(int3((int)gx + 1, (int)gy,     0));
                float4 r2 = _GrassDataTexture.Load(int3((int)gx,     (int)gy + 1, 0));
                float4 p3 = _GrassDataTexture.Load(int3((int)gx + 1, (int)gy + 1, 0));
                float4 localPos = float4(v.vertex.xyz, 1.0);
                posWS = float3(dot(r0, localPos), dot(r1, localPos), dot(r2, localPos));
                #if defined(_WIND_ON)
                // Anchor grass roots at local y <= 0 (fallback height factor from UV.y if needed).
                float hWeight = saturate(max(v.vertex.y, 0.0) * 1.5);
                float windWeight = hWeight * hWeight * max(_LocalindIntensity, 0.0);
                posWS = ApplyGrassWind(posWS, windWeight);
                #endif
                o.pos = mul(UNITY_MATRIX_VP, float4(posWS, 1.0));
                uint ur = asuint(p3.r), ug = asuint(p3.g), ub = asuint(p3.b), ua = asuint(p3.a);
                float3 grassColor = float3(f16tof32(ur & 0xFFFFu), f16tof32(ur >> 16), f16tof32(ug & 0xFFFFu));
                float3 grassNormal = float3(f16tof32(ub & 0xFFFFu), f16tof32(ub >> 16), f16tof32(ua & 0xFFFFu));
                float3 instN = float3(dot(r0.xyz, v.normal), dot(r1.xyz, v.normal), dot(r2.xyz, v.normal));
                o.normalWS = (dot(grassNormal, grassNormal) > 1e-4) ? grassNormal : instN;
                // Match official PS guard: clamp overly bright packed grass color back to _Color.rgb
                float gLen2 = dot(grassColor, grassColor);
                float3 tint = (gLen2 > 1e-4 && gLen2 <= 3.0) ? grassColor : float3(1.0, 1.0, 1.0);
                o.color = float4(baseColor * tint, _Color.a);
                #else
                posWS = mul(unity_ObjectToWorld, float4(v.vertex.xyz, 1.0)).xyz;
                #if defined(_WIND_ON)
                float hWeight = saturate(max(v.vertex.y, 0.0) * 1.5);
                float windWeight = hWeight * hWeight * max(_LocalindIntensity, 0.0);
                posWS = ApplyGrassWind(posWS, windWeight);
                #endif
                o.pos = mul(UNITY_MATRIX_VP, float4(posWS, 1.0));
                o.normalWS = UnityObjectToWorldNormal(v.normal);
                o.color = float4(baseColor * v.color.rgb, _Color.a);
                #endif

                #if defined(LIGHTMAP_ON)
                // Match official Base/ModelGrassMesh c1[10] DXBC: terrainUV = (posWS.xz - _TerrainXY.xy) / _TerrainXY.zw
                if (_TerrainXY.z > 1e-4 && _TerrainXY.w > 1e-4)
                {
                    float2 terrainUV = (posWS.xz - _TerrainXY.xy) / _TerrainXY.zw;
                    o.lmUV = terrainUV * _LmST.xy + _LmST.zw;
                }
                else
                {
                    o.lmUV = v.uv1 * _LmST.xy + _LmST.zw;
                }
                #else
                o.lmUV = float2(0.0, 0.0);
                #endif

                UNITY_TRANSFER_FOG(o, o.pos);
                return o;
            }

            float4 frag(v2f i) : SV_Target
            {
                float4 texCol = tex2D(_MainTex, i.uv);
                float alpha = texCol.a * i.color.a;
                clip(alpha - _Cutoff);
                float3 colRgb = texCol.rgb * i.color.rgb;

                #if defined(_GRASS_BLEND_ON)
                if (_GRASS_BLEND > 0.5 || _SnowGrassBlend > 0.01)
                {
                    float sBias = pow(max(abs(1.0 - texCol.g * i.color.g), 1e-4), 1.2);
                    float sAmt = saturate(1.5 * sBias);
                    float sT = saturate((sAmt * max(_SnowGrassBlend, 0.0) - 0.5) * 3.3333);
                    float sW = sT * sT * (3.0 - 2.0 * sT);
                    float3 snowCol = (dot(_SnowGrassColor.rgb, _SnowGrassColor.rgb) > 1e-4) ? _SnowGrassColor.rgb : float3(0.88, 0.92, 0.96);
                    colRgb = lerp(colRgb, snowCol, sW);
                }
                #endif

                float lenSq = dot(i.normalWS, i.normalWS);
                float3 N = (lenSq > 1e-6) ? (i.normalWS * rsqrt(lenSq)) : float3(0.0, 1.0, 0.0);
                float3 L = _MainLightPosition.xyz;
                float3 Lcol = _MainLightColor.rgb;
                if (dot(L, L) < 1e-4) L = normalize(float3(0.4, 0.82, 0.35));
                if (dot(Lcol, Lcol) < 1e-4) Lcol = float3(1.0, 0.96, 0.88);
                float ndl = saturate(dot(N, L));
                float3 sh = max(ShadeSH9(float4(N, 1.0)), float3(0.0, 0.0, 0.0));
                float3 ambient = (dot(sh, sh) > 1e-4) ? sh : float3(0.35, 0.38, 0.42);
                float indirectScale = (_IndirectLightScale > 1e-4) ? _IndirectLightScale : 1.0;
                float shadowAtten = 1.0;
                float3 gi = ambient * indirectScale;

                #if defined(LIGHTMAP_ON)
                bool hasHiRect = (_HighResUVRect.z > _HighResUVRect.x) && (_HighResUVRect.w > _HighResUVRect.y);
                bool inHiRect = hasHiRect && all(i.lmUV >= _HighResUVRect.xy) && all(i.lmUV < _HighResUVRect.zw);
                if (inHiRect && _HighResLightmap_TexelSize.z >= 16.0)
                {
                    float2 hiUV = i.lmUV * _HighResLightmapST.xy + _HighResLightmapST.zw;
                    float3 hiLm = tex2D(_HighResLightmap, hiUV).rgb;
                    if (dot(hiLm, hiLm) > 1e-5)
                    {
                        gi = (hiLm * 2.0 + ambient * 0.1) * indirectScale;
                        shadowAtten = tex2D(_HighResShadowmask, hiUV).r;
                    }
                }
                else if (unity_Lightmap_TexelSize.z >= 16.0)
                {
                    float3 lm = UNITY_SAMPLE_TEX2D(unity_Lightmap, i.lmUV).rgb;
                    if (dot(lm, lm) > 1e-5)
                    {
                        gi = (lm * 2.0 + ambient * 0.1) * indirectScale;
                        if (unity_ShadowMask_TexelSize.z >= 16.0)
                            shadowAtten = UNITY_SAMPLE_TEX2D(unity_ShadowMask, i.lmUV).r;
                    }
                }
                else if (_CustomLightmap_TexelSize.z >= 16.0)
                {
                    float3 clm = tex2D(_CustomLightmap, i.lmUV).rgb;
                    if (dot(clm, clm) > 1e-5)
                    {
                        gi = (clm * 2.0 + ambient * 0.1) * indirectScale;
                        shadowAtten = tex2D(_CustomShadowMask, i.lmUV).r;
                    }
                }
                #endif

                colRgb *= (gi + Lcol * (ndl * shadowAtten * 0.85 + 0.15));
                if (_Emission > 0.5)
                {
                    colRgb += tex2D(_EmissionMap, i.uv).rgb * _EmissionPower;
                }
                float4 col = float4(colRgb, alpha);
                UNITY_APPLY_FOG(i.fogCoord, col);
                return col;
            }
            ENDCG
        }
    }
    FallBack Off
}
