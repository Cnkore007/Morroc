// Reconstructed for macOS Metal from official DXBC (Base/GPUDrivenTerrainAtlas,
// b27aef35c2b67c45.bundle) and HappyEngine.GPUDrivenTerrain.Runtime.dll.
// Declares all 28 official properties (eliminating _HeightMap lookup warnings),
// supports both GPUDrivenTerrainCPUMock (_PatchPosition/_PatchLODTrans) and
// _SSBO_SUPPORTED (PatchList), implements LOD edge stitching, RVT/HorizonTex
// sampling with direct _SplatAtlas fallback, and named "Bake" / "16LayersBake" passes.
Shader "Base/GPUDrivenTerrainAtlas"
{
    Properties
    {
        [HDR] _Color ("Tint", Color) = (1, 1, 1, 1)
        _HeightMap ("HeightMap", 2D) = "black" {}
        _NormalMap ("NormalMap", 2D) = "bump" {}
        _UsePixelFog ("Use Pixel Fog", Float) = 0
        _SplatAtlas ("SplatAtlas", 2D) = "black" {}
        _Control ("Control (RGBA)", 2D) = "white" {}
        _Control2 ("Control2 (RGBA)", 2D) = "black" {}
        _Control3 ("Control3 (RGBA)", 2D) = "black" {}
        _Control4 ("Control4 (RGBA)", 2D) = "black" {}
        _ClipmapVTs0 ("ClipmapVT 0", 2D) = "black" {}
        _ClipmapVTs1 ("ClipmapVT 1", 2D) = "black" {}
        _ClipmapVTs2 ("ClipmapVT 2", 2D) = "black" {}
        _ClipmapVTs3 ("ClipmapVT 3", 2D) = "black" {}
        _HorizonTex ("Horizon Tex", 2D) = "black" {}
        _Index ("Index (RGBA)", 2D) = "black" {}
        _MipmapCtrl ("Mipmap Ctrl", Range(0.0125, 1)) = 0.0125
        _BorderPixels ("Border Pixels", Float) = 1
        [HideInInspector] unity_Lightmaps ("unity_Lightmaps", 2DArray) = "" {}
        [HideInInspector] unity_LightmapsInd ("unity_LightmapsInd", 2DArray) = "" {}
        [HideInInspector] unity_ShadowMasks ("unity_ShadowMasks", 2DArray) = "" {}
        _ENVIRONMENTREFLECTIONS ("Reflection", Float) = 0
        _RECEIVE_SHADOWS ("Receive Shadows", Float) = 1
        LIGHTMAP ("Lightmap ON", Float) = 1
        _CUSTOMSHADOWMASK ("Custom ShadowMask ON", Float) = 0
        _CustomShadowMaskTex ("Custom ShadowMask", 2D) = "white" {}
        [HideInInspector] _HighResLightmap ("HighRes Lightmap", 2D) = "black" {}
        [HideInInspector] _HighResShadowmask ("HighRes Shadowmask", 2D) = "white" {}
        [HideInInspector] _HighResUVRect ("HighRes UV Rect", Vector) = (0, 0, 0, 0)
        [HideInInspector] _HighResLightmapST ("HighRes Lightmap ST", Vector) = (1, 1, 0, 0)
        _TerrainDataSize ("TerrainDataSize", Vector) = (1000, 100, 1000, 0)
        _SplatCount ("Splat Count", Float) = 8
        _EvaluationFactor ("Evaluation Factor", Float) = 1
        _SplatSize ("Splat Size", Float) = 512
    }

    CGINCLUDE
    #include "UnityCG.cginc"

    sampler2D _HeightMap;
    sampler2D _NormalMap;
    sampler2D _SplatAtlas; float4 _SplatAtlas_TexelSize;
    sampler2D _Control; float4 _Control_ST;
    sampler2D _Control2;
    sampler2D _Control3;
    sampler2D _Control4;
    sampler2D _ClipmapVTs0; float4 _ClipmapVTs0_TexelSize;
    sampler2D _ClipmapVTs1; float4 _ClipmapVTs1_TexelSize;
    sampler2D _ClipmapVTs2; float4 _ClipmapVTs2_TexelSize;
    sampler2D _ClipmapVTs3; float4 _ClipmapVTs3_TexelSize;
    sampler2D _HorizonTex; float4 _HorizonTex_TexelSize;
    sampler2D _TerrainHoleMap; float4 _TerrainHoleMap_TexelSize;
    sampler2D _HighResLightmap; float4 _HighResLightmap_TexelSize;
    sampler2D _HighResShadowmask;
    float4 _HighResUVRect;
    float4 _HighResLightmapST;
    float4 _TerrainLightmapST;
    #if defined(LIGHTMAP_ON)
    float4 unity_Lightmap_TexelSize;
    float4 unity_ShadowMask_TexelSize;
    #endif

    float4 _Color;
    float4 _SquareTerrainSize;
    float4 _TerrainDataSize;
    float _PatchQuadNum;
    float _QuadSize;
    float _SplatCount;
    float _SplatSize;
    float _BorderPixels;
    float _IsInstanceIndirect;
    float4 _ClipmapLTRBs[4];
    int _ClipmapCount;

    float4x4 _ObjectToWorldMatrix;
    float4x4 _DownViewMatrix;
    float4x4 _DownProjectionMatrix;
    float4 patchScaleOffset;
    float4 patchScale;

    float4 _tilingOffset[16];
    float4 _TintColor[16];
    float _TerrainHeightWeight[16];
    float _SplatLod[16];

    float4 _MainLightPosition;
    float4 _MainLightColor;
    float _IndirectLightScale;

    float4 _PatchPosition[512];
    float4 _PatchLODTrans[512];

    #if defined(_SSBO_SUPPORTED) && (SHADER_TARGET >= 45)
    struct RenderPatch
    {
        float2 position;
        uint lod;
        uint4 lodTrans;
    };
    StructuredBuffer<RenderPatch> PatchList;
    #endif

    inline float4x4 GetTerrainObjectToWorld()
    {
        float diag = abs(_ObjectToWorldMatrix[0][0]) + abs(_ObjectToWorldMatrix[1][1]) + abs(_ObjectToWorldMatrix[2][2]);
        if (diag < 1e-4)
        {
            return float4x4(
                1, 0, 0, 0,
                0, 1, 0, 0,
                0, 0, 1, 0,
                0, 0, 0, 1);
        }
        return _ObjectToWorldMatrix;
    }

    inline float3 GetTerrainSize()
    {
        if (_SquareTerrainSize.x > 1.0 && _SquareTerrainSize.z > 1.0)
            return _SquareTerrainSize.xyz;
        if (_TerrainDataSize.x > 1.0 && _TerrainDataSize.z > 1.0)
            return _TerrainDataSize.xyz;
        return float3(1000.0, 100.0, 1000.0);
    }

    inline float2 StitchEdge(float2 localXZ, uint4 lodTrans)
    {
        float halfQ = max(_PatchQuadNum, 1.0) * 0.5;
        int maxQ = max((int)round(_PatchQuadNum), 1);
        int2 idx = (int2)floor(localXZ + float2(halfQ, halfQ) + 0.01);
        float2 outXZ = localXZ;

        if (lodTrans.x > 0u && idx.x == 0)
        {
            uint stepN = 1u << min(lodTrans.x, 8u);
            uint rem = ((uint)max(idx.y, 0)) % stepN;
            if (rem > 0u) outXZ.y += (float)(stepN - rem);
        }
        else if (lodTrans.y > 0u && idx.y == 0)
        {
            uint stepN = 1u << min(lodTrans.y, 8u);
            uint rem = ((uint)max(idx.x, 0)) % stepN;
            if (rem > 0u) outXZ.x += (float)(stepN - rem);
        }
        else if (lodTrans.z > 0u && idx.x == maxQ)
        {
            uint stepN = 1u << min(lodTrans.z, 8u);
            uint rem = ((uint)max(idx.y, 0)) % stepN;
            if (rem > 0u) outXZ.y -= (float)rem;
        }
        else if (lodTrans.w > 0u && idx.y == maxQ)
        {
            uint stepN = 1u << min(lodTrans.w, 8u);
            uint rem = ((uint)max(idx.x, 0)) % stepN;
            if (rem > 0u) outXZ.x -= (float)rem;
        }
        return outXZ;
    }

    inline float4 SampleSplatTile(int idx, float2 worldUV, float rows)
    {
        float4 to = _tilingOffset[idx];
        float2 tileST = (abs(to.x) > 1e-5 || abs(to.y) > 1e-5) ? to.xy : float2(16.0, 16.0);
        float2 localUV = frac(worldUV * tileST + to.zw);
        float splatSz = max(_SplatSize, 16.0);
        float border = max(_BorderPixels, 0.0);
        float denom = splatSz + 2.0 * border;
        float2 paddedUV = localUV * (splatSz / denom) + (border / denom);
        float colIdx = (float)(idx & 3);
        float rowIdx = (float)(idx >> 2);
        float2 atlasUV = (float2(colIdx, rowIdx) + paddedUV) * float2(0.25, 1.0 / max(rows, 1.0));
        float4 c = tex2Dlod(_SplatAtlas, float4(atlasUV, 0.0, 0.0));
        float3 tint = _TintColor[idx].rgb;
        if (tint.r + tint.g + tint.b > 1e-4) c.rgb *= tint;
        return c;
    }

    inline float3 SampleTerrainSplatLayers(float2 controlUV, float2 worldUV, int maxLayers)
    {
        int layerCount = clamp((int)round(max(_SplatCount, 1.0)), 1, maxLayers);
        float rows = ceil(max(_SplatCount, 1.0) / 8.0) * 2.0;
        if (maxLayers > 8 && rows < 4.0) rows = 4.0;
        if (rows < 2.0) rows = 2.0;

        float4 c0 = tex2D(_Control, controlUV);
        float4 c1 = tex2D(_Control2, controlUV);
        float w[16];
        w[0] = c0.r; w[1] = c0.g; w[2] = c0.b; w[3] = c0.a;
        w[4] = c1.r; w[5] = c1.g; w[6] = c1.b; w[7] = c1.a;
        if (maxLayers > 8 && layerCount > 8)
        {
            float4 c2 = tex2D(_Control3, controlUV);
            float4 c3 = tex2D(_Control4, controlUV);
            w[8]  = c2.r; w[9]  = c2.g; w[10] = c2.b; w[11] = c2.a;
            w[12] = c3.r; w[13] = c3.g; w[14] = c3.b; w[15] = c3.a;
        }
        else
        {
            w[8] = 0; w[9] = 0; w[10] = 0; w[11] = 0;
            w[12] = 0; w[13] = 0; w[14] = 0; w[15] = 0;
        }

        float3 acc = float3(0.0, 0.0, 0.0);
        float wSum = 0.0;
        [unroll]
        for (int i = 0; i < 16; i++)
        {
            float wi = w[i];
            if (i < layerCount && wi >= 0.005)
            {
                acc += SampleSplatTile(i, worldUV, rows).rgb * wi;
                wSum += wi;
            }
        }
        if (wSum > 1e-4) return acc / wSum;
        return SampleSplatTile(0, worldUV, rows).rgb;
    }

    struct terrain_appdata
    {
        float4 vertex : POSITION;
        float2 uv : TEXCOORD0;
        float3 normal : NORMAL;
        uint instanceID : SV_InstanceID;
    };

    struct terrain_v2f
    {
        float4 pos : SV_POSITION;
        float4 uv : TEXCOORD0;       // xy = controlUV, zw = heightUV
        float4 worldPos : TEXCOORD1; // xyz = worldPos, w = clipmapLevel
        float3 normalWS : TEXCOORD2;
        UNITY_FOG_COORDS(3)
    };

    terrain_v2f vert_terrain(terrain_appdata v)
    {
        terrain_v2f o;
        float2 patchPos = float2(0.0, 0.0);
        uint lod = 0u;
        uint4 lodTrans = uint4(0u, 0u, 0u, 0u);

        #if defined(_SSBO_SUPPORTED) && (SHADER_TARGET >= 45)
        if (_IsInstanceIndirect > 0.5)
        {
            RenderPatch p = PatchList[v.instanceID];
            patchPos = p.position;
            lod = p.lod;
            lodTrans = p.lodTrans;
        }
        else
        #endif
        {
            uint idx = min(v.instanceID, 511u);
            float4 pp = _PatchPosition[idx];
            float4 lt = _PatchLODTrans[idx];
            patchPos = pp.xy;
            lod = (uint)max(round(pp.z), 0.0);
            lodTrans = (uint4)max(round(lt), 0.0);
        }

        float2 stitched = StitchEdge(v.vertex.xz, lodTrans);
        float qAcc = (_QuadSize > 1e-4) ? _QuadSize : 1.0;
        float scale = exp2((float)min(lod, 8u)) * qAcc;
        float2 localXZ = stitched * scale + patchPos;
        float3 tSize = GetTerrainSize();
        float2 hUV = saturate(localXZ / max(tSize.xz, float2(1e-4, 1e-4)));
        float h = tex2Dlod(_HeightMap, float4(hUV, 0.0, 0.0)).r * tSize.y;

        float4x4 o2w = GetTerrainObjectToWorld();
        float3 wp = mul(o2w, float4(localXZ.x, h, localXZ.y, 1.0)).xyz;
        float3 nSample = tex2Dlod(_NormalMap, float4(hUV, 0.0, 0.0)).xyz * 2.0 - 1.0;
        float3 nWS = (dot(nSample, nSample) > 1e-3) ? normalize(nSample) : float3(0.0, 1.0, 0.0);

        float2 dataSize = (_TerrainDataSize.x > 1.0 && _TerrainDataSize.z > 1.0) ? _TerrainDataSize.xz : tSize.xz;
        float2 rawCtrl = localXZ / max(dataSize, float2(1e-4, 1e-4));
        float2 st = (abs(_Control_ST.x) > 1e-5 || abs(_Control_ST.y) > 1e-5) ? _Control_ST.xy : float2(1.0, 1.0);
        o.uv = float4(rawCtrl * st + _Control_ST.zw, hUV);
        o.worldPos = float4(wp, 0.0);
        o.normalWS = nWS;
        o.pos = UnityWorldToClipPos(wp);
        UNITY_TRANSFER_FOG(o, o.pos);
        return o;
    }

    struct bake_appdata
    {
        float4 vertex : POSITION;
        float2 uv : TEXCOORD0;
    };

    struct bake_v2f
    {
        float4 pos : SV_POSITION;
        float4 uv : TEXCOORD0; // xy = controlUV, zw = terrainUV
    };

    bake_v2f vert_bake(bake_appdata v)
    {
        bake_v2f o;
        float2 worldXZ = v.vertex.xz * patchScaleOffset.xy + patchScaleOffset.zw;
        float4x4 o2w = GetTerrainObjectToWorld();
        float4 wp = mul(o2w, float4(worldXZ.x, v.vertex.y, worldXZ.y, 1.0));
        float4 vp = mul(_DownViewMatrix, wp);
        o.pos = mul(_DownProjectionMatrix, vp);
        float3 tSize = GetTerrainSize();
        float2 dataSize = (_TerrainDataSize.x > 1.0 && _TerrainDataSize.z > 1.0) ? _TerrainDataSize.xz : tSize.xz;
        float2 uv01 = (worldXZ - patchScale.zw) / max(dataSize, float2(1e-4, 1e-4));
        float2 st = (abs(_Control_ST.x) > 1e-5 || abs(_Control_ST.y) > 1e-5) ? _Control_ST.xy : float2(1.0, 1.0);
        o.uv = float4(uv01 * st + _Control_ST.zw, uv01);
        return o;
    }
    ENDCG

    SubShader
    {
        Tags { "Queue"="Geometry" "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" }
        LOD 100

        // Pass 0: ForwardLit
        Pass
        {
            Name "ForwardLit"
            Cull Off
            ZWrite On
            ZTest LEqual

            CGPROGRAM
            #pragma target 4.5
            #pragma vertex vert_terrain
            #pragma fragment frag
            #pragma multi_compile_fog
            #pragma multi_compile _ _SSBO_SUPPORTED
            #pragma multi_compile _ _SIMPLE_RVT _HORIZONVIEW
            #pragma multi_compile _ LIGHTMAP_ON

            float4 frag(terrain_v2f i) : SV_Target
            {
                if (_TerrainHoleMap_TexelSize.z >= 16.0)
                {
                    clip(tex2D(_TerrainHoleMap, i.uv.zw).r - 0.5);
                }
                float3 albedo = float3(0.0, 0.0, 0.0);
                bool sampled = false;

                #ifdef _SIMPLE_RVT
                if (_ClipmapVTs0_TexelSize.z >= 16.0)
                {
                    float2 span = max(_ClipmapLTRBs[0].zw - _ClipmapLTRBs[0].xy, float2(1.0, 1.0));
                    float2 rvtUV = frac(i.worldPos.xz / span);
                    float3 rvtCol = tex2D(_ClipmapVTs0, rvtUV).rgb;
                    if (dot(rvtCol, rvtCol) > 1e-5)
                    {
                        albedo = rvtCol;
                        sampled = true;
                    }
                }
                #endif

                if (!sampled && _HorizonTex_TexelSize.z >= 16.0)
                {
                    albedo = tex2D(_HorizonTex, i.uv.zw).rgb;
                    sampled = true;
                }

                if (!sampled)
                {
                    albedo = SampleTerrainSplatLayers(i.uv.xy, i.uv.zw, (_SplatCount > 8.5) ? 16 : 8);
                }

                float3 tint = (_Color.r + _Color.g + _Color.b > 1e-4) ? _Color.rgb : float3(1.0, 1.0, 1.0);
                albedo *= tint;

                float3 N = normalize(i.normalWS);
                float3 L = _MainLightPosition.xyz;
                float3 Lcol = _MainLightColor.rgb;
                if (dot(L, L) < 1e-4) L = normalize(float3(0.4, 0.82, 0.35));
                if (dot(Lcol, Lcol) < 1e-4) Lcol = float3(1.0, 0.96, 0.88);

                float ndl = saturate(dot(N, L));
                float3 sh = max(ShadeSH9(float4(N, 1.0)), float3(0.0, 0.0, 0.0));
                float3 hemi = lerp(float3(0.28, 0.30, 0.35), float3(0.48, 0.52, 0.58), N.y * 0.5 + 0.5);
                float3 ambient = (dot(sh, sh) > 1e-4) ? sh : hemi;
                float indirectScale = (_IndirectLightScale > 1e-4) ? _IndirectLightScale : 1.0;
                float3 gi = ambient * indirectScale;
                float shadowAtten = 1.0;

                #if defined(LIGHTMAP_ON)
                float2 lmUV = i.uv.zw * ((dot(_TerrainLightmapST.xy, _TerrainLightmapST.xy) > 1e-6) ? _TerrainLightmapST.xy : float2(1.0, 1.0)) + _TerrainLightmapST.zw;
                bool hasHiRect = (_HighResUVRect.z > _HighResUVRect.x) && (_HighResUVRect.w > _HighResUVRect.y);
                bool inHiRect = hasHiRect && all(lmUV >= _HighResUVRect.xy) && all(lmUV < _HighResUVRect.zw);
                if (inHiRect && _HighResLightmap_TexelSize.z >= 16.0)
                {
                    float2 hiUV = lmUV * _HighResLightmapST.xy + _HighResLightmapST.zw;
                    float3 hiLm = tex2D(_HighResLightmap, hiUV).rgb;
                    if (dot(hiLm, hiLm) > 1e-5)
                    {
                        gi = (hiLm * 2.0 + ambient * 0.1) * indirectScale;
                        shadowAtten = tex2D(_HighResShadowmask, hiUV).r;
                    }
                }
                else if (unity_Lightmap_TexelSize.z >= 16.0)
                {
                    float3 lm = UNITY_SAMPLE_TEX2D(unity_Lightmap, lmUV).rgb;
                    if (dot(lm, lm) > 1e-5)
                    {
                        gi = (lm * 2.0 + ambient * 0.1) * indirectScale;
                        if (unity_ShadowMask_TexelSize.z >= 16.0)
                            shadowAtten = UNITY_SAMPLE_TEX2D(unity_ShadowMask, lmUV).r;
                    }
                }
                #endif

                float3 lit = albedo * (gi + Lcol * (ndl * shadowAtten * 0.85 + 0.15));

                float4 col = float4(lit, 1.0);
                UNITY_APPLY_FOG(i.fogCoord, col);
                return col;
            }
            ENDCG
        }

        // Pass 1: ShadowCaster
        Pass
        {
            Name "ShadowCaster"
            Tags { "LightMode"="ShadowCaster" }
            Cull Back
            ZWrite On
            ZTest LEqual

            CGPROGRAM
            #pragma target 4.5
            #pragma vertex vert_terrain
            #pragma fragment frag_empty
            #pragma multi_compile _ _SSBO_SUPPORTED
            float4 frag_empty(terrain_v2f i) : SV_Target
            {
                if (_TerrainHoleMap_TexelSize.z >= 16.0)
                {
                    clip(tex2D(_TerrainHoleMap, i.uv.zw).r - 0.5);
                }
                return 0;
            }
            ENDCG
        }

        // Pass 2: DepthOnly
        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode"="DepthOnly" }
            Cull Back
            ZWrite On
            ZTest LEqual
            ColorMask 0

            CGPROGRAM
            #pragma target 4.5
            #pragma vertex vert_terrain
            #pragma fragment frag_depth
            #pragma multi_compile _ _SSBO_SUPPORTED
            float4 frag_depth(terrain_v2f i) : SV_Target { return 0; }
            ENDCG
        }

        // Pass 3: RVT / Horizon Bake (<= 8 layers)
        Pass
        {
            Name "Bake"
            Cull Off
            ZWrite Off
            ZTest Always

            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_bake
            #pragma fragment frag_bake8
            float4 frag_bake8(bake_v2f i) : SV_Target
            {
                return float4(SampleTerrainSplatLayers(i.uv.xy, i.uv.zw, 8), 1.0);
            }
            ENDCG
        }

        // Pass 4: RVT / Horizon Bake (<= 16 layers)
        Pass
        {
            Name "16LayersBake"
            Cull Off
            ZWrite Off
            ZTest Always

            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_bake
            #pragma fragment frag_bake16
            float4 frag_bake16(bake_v2f i) : SV_Target
            {
                return float4(SampleTerrainSplatLayers(i.uv.xy, i.uv.zw, 16), 1.0);
            }
            ENDCG
        }
    }
    FallBack Off
}
