// Mac Metal reconstruction of ROMeta/3DCharacter/ShowBase (b27aef35c2b67c45.bundle).
// Reads official _BaseMap / _BaseColor / _ShadowTex / _ShadowColor / _EmissionColor / _Rim* slots.
Shader "ROMeta/3DCharacter/ShowBase"
{
    Properties
    {
        _CullMode ("Cull Mode", Float) = 2
        _StencilRef ("Stencil Ref", Float) = 0
        _BaseColor ("Base Color", Color) = (1,1,1,1)
        _AC_Color ("AC Color", Color) = (1,1,1,1)
        _EmissionColor ("Emission Color", Color) = (0,0,0,0)
        _LocalMetalStrength ("Metal Strength", Float) = 0
        _BaseMap ("Base Map", 2D) = "white" {}
        _Sequence ("Sequence", Vector) = (1,1,0,0)
        _Cutoff ("Alpha Cutoff", Range(0,1)) = 0.5
        _Alpha ("Alpha", Range(0,1)) = 1
        _ShadowTex ("Shadow Tex", 2D) = "white" {}
        _ShadowColor ("Shadow Color", Color) = (0.72,0.72,0.78,1)
        _DirectionControl ("Direction Control", Vector) = (0.4,0.8,0.45,0)
        _LightingThr ("Lighting Threshold", Range(0,1)) = 0.5
        _SoftEdge ("Soft Edge", Range(0,1)) = 0.15
        _MatCapToggle ("MatCap Toggle", Float) = 0
        _MatCapTex ("MatCap Tex", 2D) = "black" {}
        _MatcapStrength ("MatCap Strength", Range(0,2)) = 0
        _MatcapContrast ("MatCap Contrast", Range(0,2)) = 1
        _StreamEffectTex ("Stream Effect Tex", 2D) = "black" {}
        _uvStreamEffectSpeedX ("Stream Speed X", Float) = 0
        _uvStreamEffectSpeedY ("Stream Speed Y", Float) = 0
        _StreamEffectColor ("Stream Color", Color) = (1,1,1,1)
        _StreamEffectIntensity ("Stream Intensity", Float) = 0
        _RemoveBloom ("Remove Bloom", Float) = 0
        _BloomThreshold ("Bloom Threshold", Range(0,2)) = 1
        _OutlineOfColor ("Outline Color", Color) = (0.15,0.12,0.12,1)
        _OutlineWeight ("Outline Weight", Range(0,1)) = 0
        _OutlineWidth ("Outline Width", Range(0,1)) = 0
        _RimRange ("Rim Range", Range(0,1)) = 0.5
        _RimIntensity ("Rim Intensity", Float) = 0
        _RimLightColor ("Rim Light Color", Color) = (1,1,1,1)
        _StencilValue ("Stencil Value", Float) = 0
        _StencilComp ("Stencil Comp", Float) = 8
    }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        LOD 200

        Pass
        {
            Name "UniversalForward"
            Tags { "LightMode"="UniversalForward" }
            Cull [_CullMode]
            ZWrite On
            ZTest LEqual
            Stencil { Ref [_StencilRef] Comp Always Pass Replace }

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile _ _ALPHATEST_ON
            #pragma multi_compile _ GPUSKIN_ON
            #pragma multi_compile_fog

            Texture2D _BaseMap;
            SamplerState sampler_BaseMap;
            Texture2D _ShadowTex;
            SamplerState sampler_ShadowTex;

            #ifdef GPUSKIN_ON
            Texture2D _GlobalBoneMatricesTexture;
            float4 _GlobalBoneMatricesTextureSize;
            #endif

            float4x4 unity_MatrixVP;
            float3 _WorldSpaceCameraPos;
            float4 unity_FogParams;
            float4 unity_FogColor;

            cbuffer UnityPerDraw
            {
                float4x4 unity_ObjectToWorld;
                float4x4 unity_WorldToObject;
                float4 unity_LODFade;
                float4 unity_WorldTransformParams;
                float4 unity_RenderingLayer;
                half4 unity_LightData;
                half4 unity_LightIndices[2];
                float4 unity_ProbesOcclusion;
                float4 unity_SpecCube0_HDR;
                float4 unity_SpecCube1_HDR;
                float4 unity_SpecCube0_BoxMax;
                float4 unity_SpecCube0_BoxMin;
                float4 unity_SpecCube0_ProbePosition;
                float4 unity_SpecCube1_BoxMax;
                float4 unity_SpecCube1_BoxMin;
                float4 unity_SpecCube1_ProbePosition;
                float4 unity_LightmapST;
            };

            cbuffer UnityPerMaterial
            {
                float4 _BaseMap_ST;
                float4 _Sequence;
                float4 _BaseColor;
                float4 _AC_Color;
                float4 _EmissionColor;
                float4 _ShadowColor;
                float4 _DirectionControl;
                float4 _RimLightColor;
                float _Cutoff;
                float _Alpha;
                float _LightingThr;
                float _SoftEdge;
                float _RimRange;
                float _RimIntensity;
            };

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                float2 uv : TEXCOORD0;
                #ifdef GPUSKIN_ON
                float4 weights : BLENDWEIGHTS;
                uint4 indices : BLENDINDICES;
                #endif
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                float2 uv : TEXCOORD0;
                float3 normalWS : TEXCOORD1;
                float3 worldPos : TEXCOORD2;
                float fogCoord : TEXCOORD3;
            };

            #ifdef GPUSKIN_ON
            float3x4 LoadBoneMatrix(uint matrixIndex, uint texW, uint texH, uint groupH)
            {
                uint matricesPerBlock = max(1u, (groupH * texW) / 3u);
                uint block = matrixIndex / matricesPerBlock;
                uint inBlock = matrixIndex - block * matricesPerBlock;
                uint x = (inBlock / groupH) * 3u;
                uint y = (inBlock % groupH) + block * groupH;
                if (x + 2u >= texW || y >= texH)
                {
                    return float3x4(
                        float4(1, 0, 0, 0),
                        float4(0, 1, 0, 0),
                        float4(0, 0, 1, 0)
                    );
                }
                float4 r0 = _GlobalBoneMatricesTexture.Load(int3(x + 0u, y, 0));
                float4 r1 = _GlobalBoneMatricesTexture.Load(int3(x + 1u, y, 0));
                float4 r2 = _GlobalBoneMatricesTexture.Load(int3(x + 2u, y, 0));
                return float3x4(r0, r1, r2);
            }

            void ApplyGpuSkin(inout float3 posOS, inout float3 normalOS, float4 weights, uint4 indices)
            {
                if (unity_LightmapST.y >= 0.5 || _GlobalBoneMatricesTextureSize.x < 3.0 || _GlobalBoneMatricesTextureSize.w < 1.0)
                    return;
                uint texW = max(1u, (uint)(_GlobalBoneMatricesTextureSize.x + 0.5));
                uint texH = max(1u, (uint)(_GlobalBoneMatricesTextureSize.y + 0.5));
                uint groupH = max(1u, (uint)(_GlobalBoneMatricesTextureSize.w + 0.5));
                uint baseOffset = (uint)max(0, (int)(unity_LightmapST.x + 0.5));
                float w0 = max(0.0, weights.x);
                float w1 = max(0.0, weights.y);
                float w2 = max(0.0, weights.z);
                float w012 = w0 + w1 + w2;
                float3x4 skinMat = 0.0;
                if (w012 < 1e-4)
                {
                    // 1-bone meshes (e.g. head meshes with BlendIndices UInt32x1 and no BlendWeight stream).
                    skinMat = LoadBoneMatrix(baseOffset + indices.x, texW, texH, groupH);
                }
                else
                {
                    // On Metal, missing vertex weight components default to (0, 0, 0, 1):
                    // a 2-bone Float32x2 mesh arrives with weights.zw = (0, 1) and indices.w = 1,
                    // which would otherwise add +1.0 * bone[1] on top of the already-normalized w0+w1.
                    float w3 = saturate(1.0 - w012);
                    if (abs(w0 + w1 - 1.0) < 1e-3 && w2 < 1e-5) w3 = 0.0;
                    if (w0 > 0.0) skinMat += LoadBoneMatrix(baseOffset + indices.x, texW, texH, groupH) * w0;
                    if (w1 > 0.0) skinMat += LoadBoneMatrix(baseOffset + indices.y, texW, texH, groupH) * w1;
                    if (w2 > 0.0) skinMat += LoadBoneMatrix(baseOffset + indices.z, texW, texH, groupH) * w2;
                    if (w3 > 0.0) skinMat += LoadBoneMatrix(baseOffset + indices.w, texW, texH, groupH) * w3;
                }
                float4 p4 = float4(posOS, 1.0);
                float4 n4 = float4(normalOS, 0.0);
                posOS = float3(dot(skinMat[0], p4), dot(skinMat[1], p4), dot(skinMat[2], p4));
                normalOS = float3(dot(skinMat[0], n4), dot(skinMat[1], n4), dot(skinMat[2], n4));
            }
            #endif

            v2f vert(appdata v)
            {
                v2f o;
                float3 posOS = v.vertex.xyz;
                float3 normalOS = v.normal;
                #ifdef GPUSKIN_ON
                ApplyGpuSkin(posOS, normalOS, v.weights, v.indices);
                #endif
                float4 wp = mul(unity_ObjectToWorld, float4(posOS, 1.0));
                o.pos = mul(unity_MatrixVP, wp);
                o.worldPos = wp.xyz;
                float2 baseUV = v.uv * _BaseMap_ST.xy + _BaseMap_ST.zw;
                float2 seqSize = max(_Sequence.xy, float2(1.0, 1.0));
                float2 seqCell = floor(_Sequence.zw);
                o.uv = float2(
                    (baseUV.x + seqCell.x) / seqSize.x,
                    (baseUV.y + (seqSize.y - 1.0 - seqCell.y)) / seqSize.y
                );
                o.normalWS = mul(normalOS, (float3x3)unity_WorldToObject);
                o.fogCoord = o.pos.z;
                return o;
            }

            float4 frag(v2f i) : SV_Target
            {
                float4 albedo = _BaseMap.Sample(sampler_BaseMap, i.uv) * _BaseColor;
                #ifdef _ALPHATEST_ON
                clip(albedo.a - _Cutoff);
                #endif
                float4 shadowSample = _ShadowTex.Sample(sampler_ShadowTex, i.uv);
                float3 n = normalize(i.normalWS + float3(0, 1e-5, 0));
                float3 lDir = (dot(_DirectionControl.xyz, _DirectionControl.xyz) > 1e-4)
                    ? normalize(_DirectionControl.xyz)
                    : normalize(float3(0.4, 0.8, 0.45));
                float ndl = dot(n, lDir) * 0.5 + 0.5;
                float soft = max(_SoftEdge, 0.05);
                float ramp = smoothstep(_LightingThr - soft, _LightingThr + soft, ndl);
                float3 shadowTint = (dot(_ShadowColor.rgb, _ShadowColor.rgb) > 1e-4) ? _ShadowColor.rgb : float3(0.72, 0.72, 0.78);
                float3 shadeCol = lerp(albedo.rgb * shadowSample.rgb * shadowTint, albedo.rgb, ramp);
                float3 viewDir = normalize(_WorldSpaceCameraPos - i.worldPos + float3(0, 1e-5, 0));
                float rimBase = saturate(1.0 - saturate(dot(n, viewDir)));
                float rim = smoothstep(saturate(1.0 - _RimRange), 1.0, rimBase) * saturate(_RimIntensity);
                float3 rgb = shadeCol + _EmissionColor.rgb * _EmissionColor.a + _RimLightColor.rgb * rim;
                #if defined(FOG_LINEAR) || defined(FOG_EXP) || defined(FOG_EXP2)
                float fogFactor = saturate(i.fogCoord * unity_FogParams.z + unity_FogParams.w);
                rgb = lerp(unity_FogColor.rgb, rgb, fogFactor);
                #endif
                return float4(rgb, saturate(albedo.a * (_Alpha > 0.0 ? _Alpha : 1.0)));
            }
            ENDHLSL
        }
    }
    FallBack Off
}
