// Reconstructed for macOS Metal from official DXBC (Base/GPUDrivenTerrainAtlasHole,
// b27aef35c2b67c45.bundle). Adds _TerrainHoleMap cutout support on top of
// Base/GPUDrivenTerrainAtlas.
Shader "Base/GPUDrivenTerrainAtlasHole"
{
    Properties
    {
        [HDR] _Color ("Tint", Color) = (1, 1, 1, 1)
        _HeightMap ("HeightMap", 2D) = "black" {}
        _NormalMap ("NormalMap", 2D) = "bump" {}
        _TerrainHoleMap ("TerrainHoleMap", 2D) = "white" {}
        _SplatAtlas ("SplatAtlas", 2D) = "black" {}
        _UsePixelFog ("Use Pixel Fog", Float) = 0
        _Control ("Control (RGBA)", 2D) = "white" {}
        _Control2 ("Control2 (RGBA)", 2D) = "black" {}
        _Control3 ("Control3 (RGBA)", 2D) = "black" {}
        _Control4 ("Control4 (RGBA)", 2D) = "black" {}
        _Index ("Index (RGBA)", 2D) = "black" {}
        _MipmapCtrl ("Mipmap Ctrl", Range(0.0125, 1)) = 0.0125
        _BorderPixels ("Border Pixels", Float) = 4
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

    SubShader
    {
        Tags { "Queue"="Geometry" "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" }
        LOD 100

        UsePass "Base/GPUDrivenTerrainAtlas/FORWARDLIT"
        UsePass "Base/GPUDrivenTerrainAtlas/SHADOWCASTER"
        UsePass "Base/GPUDrivenTerrainAtlas/DEPTHONLY"
        UsePass "Base/GPUDrivenTerrainAtlas/BAKE"
        UsePass "Base/GPUDrivenTerrainAtlas/16LAYERSBAKE"
    }
    FallBack Off
}
