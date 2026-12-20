// Reconstructed for macOS Metal (Soft Mask/HappyEngine/UberUI/Main).
// Shares the full UberUI/Main reconstruction and declares identical properties.
Shader "Soft Mask/HappyEngine/UberUI/Main"
{
    Properties
    {
        _MainTex ("Texture", 2D) = "white" {}
        _Main_Intensity ("Main Intensity", Range(0, 5)) = 1
        _MainTex_Channel ("Main Channel", Float) = 0
        _MainTex_Clamp ("Main Clamp", Float) = 0
        _Main_Is_Polar ("Main Is Polar", Float) = 0
        _Main_Tilling ("Main Tiling", Vector) = (1, 1, 0, 0)
        _MainTexCustom ("Main Custom Data", Float) = 0
        _Main_Offset ("Main Offset", Vector) = (0, 0, 0, 0)
        _Main_Center ("Main Center", Vector) = (1, 1, 0, 0)
        _Main_Panner ("Main Panner", Vector) = (0, 0, 0, 0)
        _Main_Anchor ("Main Anchor", Vector) = (0.5, 0.5, 0, 0)
        _Main_Rotation ("Main Rotation", Range(-1, 1)) = 0
        _Main_Rotation_Speed ("Main Rotation Speed", Float) = 0

        _USE_MASK ("Use Mask", Float) = 0
        _MaskTex ("Mask Tex", 2D) = "white" {}
        _Mask_Intensity ("Mask Intensity", Range(0, 5)) = 1
        _MaskTex_Channel ("Mask Channel", Float) = 0
        _MaskTex_Clamp ("Mask Clamp", Float) = 0
        _Mask_Is_Polar ("Mask Is Polar", Float) = 0
        _Mask_Tilling ("Mask Tiling", Vector) = (1, 1, 0, 0)
        _Mask_Offset ("Mask Offset", Vector) = (0, 0, 0, 0)
        _Mask_Center ("Mask Center", Vector) = (1, 1, 0, 0)
        _Mask_Panner ("Mask Panner", Vector) = (0, 0, 0, 0)
        _Mask_Anchor ("Mask Anchor", Vector) = (0.5, 0.5, 0, 0)
        _Mask_Rotation ("Mask Rotation", Range(-1, 1)) = 0
        _Mask_Rotation_Speed ("Mask Rotation Speed", Float) = 0
        _MaskIsDistort ("Mask Is Distort", Float) = 0

        _USE_MASK2 ("Use Mask2", Float) = 0
        _MaskTex2 ("Mask Tex2", 2D) = "white" {}
        _Mask_Intensity2 ("Mask Intensity2", Range(0, 5)) = 1
        _MaskTex_Channel2 ("Mask Channel2", Float) = 0
        _MaskTex_Clamp2 ("Mask Clamp2", Float) = 0
        _Mask_Is_Polar2 ("Mask Is Polar2", Float) = 0
        _Mask_Tilling2 ("Mask Tiling2", Vector) = (1, 1, 0, 0)
        _MaskTexCustom2 ("Mask2 Custom Data", Float) = 0
        _Mask_Offset2 ("Mask Offset2", Vector) = (0, 0, 0, 0)
        _Mask_Center2 ("Mask Center2", Vector) = (1, 1, 0, 0)
        _Mask_Panner2 ("Mask Panner2", Vector) = (0, 0, 0, 0)
        _Mask_Anchor2 ("Mask Anchor2", Vector) = (0.5, 0.5, 0, 0)
        _Mask_Rotation2 ("Mask Rotation2", Range(-1, 1)) = 0
        _Mask_Rotation_Speed2 ("Mask Rotation Speed2", Float) = 0
        _MaskIsDistort2 ("Mask Is Distort2", Float) = 0

        _USE_DISTORT ("Use Distort", Float) = 0
        _DistortTex ("Distort Tex", 2D) = "white" {}
        _DistortStrength ("Distort Strength", Float) = 0
        _DistortTex_Channel ("Distort Channel", Float) = 0
        _DistortTex_Clamp ("Distort Clamp", Float) = 0
        _DistortIsEnableX ("Distort Enable X", Range(0, 1)) = 1
        _DistortIsEnableY ("Distort Enable Y", Range(0, 1)) = 1
        _Distort_Is_Polar ("Distort Is Polar", Float) = 0
        _Distort_Tilling ("Distort Tiling", Vector) = (1, 1, 0, 0)
        _Distort_Offset ("Distort Offset", Vector) = (0, 0, 0, 0)
        _Distort_Center ("Distort Center", Vector) = (1, 1, 0, 0)
        _Distort_Panner ("Distort Panner", Vector) = (0, 0, 0, 0)
        _Distort_Anchor ("Distort Anchor", Vector) = (0.5, 0.5, 0, 0)
        _Distort_Rotation ("Distort Rotation", Range(-1, 1)) = 0
        _Distort_Rotation_Speed ("Distort Rotation Speed", Float) = 0

        _USE_DISTORT_GRADIENT ("Use Distort Gradient", Float) = 0
        _DistortGradientTex ("Distort Gradient Tex", 2D) = "white" {}
        _DistortGradient_Intensity ("Distort Gradient Intensity", Range(0, 5)) = 1
        _DistortGradientTex_Channel ("Distort Gradient Channel", Float) = 0
        _DistortGradient_Is_Polar ("Distort Gradient Is Polar", Float) = 0
        _DistortGradientRotation ("Distort Gradient Rotation", Range(-1, 1)) = 0
        _DistortGradientTilling ("Distort Gradient Tiling", Vector) = (1, 1, 0, 0)
        _DistortGradientOffset ("Distort Gradient Offset", Vector) = (0, 0, 0, 0)

        _USE_DISSOLVE ("Use Dissolve", Float) = 0
        _DissolveTex ("Dissolve Tex", 2D) = "black" {}
        _Dissolve_Intensity ("Dissolve Intensity", Float) = 1
        _DissolveTex_Channel ("Dissolve Channel", Float) = 0
        _DissolveTex_Clamp ("Dissolve Clamp", Float) = 0
        _Dissolve_Is_Polar ("Dissolve Is Polar", Float) = 0
        _Dissolve_Tilling ("Dissolve Tiling", Vector) = (1, 1, 0, 0)
        _DissolveCustom ("Dissolve Custom Data", Float) = 0
        _Dissolve_Offset ("Dissolve Offset", Vector) = (0, 0, 0, 0)
        _Dissolve_Center ("Dissolve Center", Vector) = (1, 1, 0, 0)
        _Dissolve_Panner ("Dissolve Panner", Vector) = (0, 0, 0, 0)
        _Dissolve_Anchor ("Dissolve Anchor", Vector) = (0.5, 0.5, 0, 0)
        _Dissolve_Rotation ("Dissolve Rotation", Range(-1, 1)) = 0
        _Dissolve_Rotation_Speed ("Dissolve Rotation Speed", Float) = 0
        _DoubleDissolveCustom ("Double Dissolve Custom Data", Float) = 0
        _DissolveEdgeColor ("Dissolve Edge Color", Color) = (1, 1, 1, 1)
        _DissolveStrength ("Dissolve Strength", Float) = 0
        _DissolveWidth ("Dissolve Width", Range(0, 0.5)) = 0
        _DissolveSmooth ("Dissolve Smooth", Range(0, 1)) = 0
        _DissolveStrength2 ("Dissolve Strength 2", Float) = 0
        _DissolveWidth2 ("Dissolve Width 2", Range(0, 0.5)) = 0
        _DissolveSmooth2 ("Dissolve Smooth 2", Range(0, 1)) = 0
        _DissolveIsDistort ("Dissolve Is Distort", Float) = 0

        _USE_DISSOLVE_GRADIENT ("Use Dissolve Gradient", Float) = 0
        _DissolveGradientTex ("Dissolve Gradient Tex", 2D) = "white" {}
        _DissolveGradientIntensity ("Dissolve Gradient Intensity", Range(0, 5)) = 1
        _DissolveTexGradient_Channel ("Dissolve Gradient Channel", Float) = 0
        _DissolveGradient_Is_Polar ("Dissolve Gradient Is Polar", Float) = 0
        _DissolveGradientRotation ("Dissolve Gradient Rotation", Range(-1, 1)) = 0
        _DissolveGradientTilling ("Dissolve Gradient Tiling", Vector) = (1, 1, 0, 0)
        _DissolveGradientOffset ("Dissolve Gradient Offset", Vector) = (0, 0, 0, 0)
        _DissolveGradientIsDistort ("Dissolve Gradient Is Distort", Float) = 0

        [Enum(UnityEngine.Rendering.CullMode)] _cull ("Cull Mode", Float) = 2
        [Enum(UnityEngine.Rendering.BlendMode)] _SrcBlend ("Src Blend Mode", Float) = 5
        [Enum(UnityEngine.Rendering.BlendMode)] _DstBlend ("Dst Blend Mode", Float) = 10
        [Enum(UnityEngine.Rendering.BlendMode)] _srcAlphaBlend ("Src Alpha Blend Mode", Float) = 5
        [Enum(UnityEngine.Rendering.BlendMode)] _dstAlphaBlend ("Dst Alpha Blend Mode", Float) = 10
        _StencilComp ("Stencil Comparison", Float) = 8
        _Stencil ("Stencil ID", Float) = 0
        _StencilOp ("Stencil Operation", Float) = 0
        _StencilWriteMask ("Stencil Write Mask", Float) = 255
        _StencilReadMask ("Stencil Read Mask", Float) = 255
        _ColorMask ("Color Mask", Float) = 15
    }
    SubShader
    {
        Tags
        {
            "Queue"="Transparent"
            "IgnoreProjector"="True"
            "RenderType"="Transparent"
            "PreviewType"="Plane"
            "CanUseSpriteAtlas"="True"
        }
        Stencil
        {
            Ref [_Stencil]
            Comp [_StencilComp]
            Pass [_StencilOp]
            ReadMask [_StencilReadMask]
            WriteMask [_StencilWriteMask]
        }
        Cull [_cull]
        Lighting Off
        ZWrite Off
        ZTest LEqual
        Blend [_SrcBlend] [_DstBlend], [_srcAlphaBlend] [_dstAlphaBlend]
        ColorMask [_ColorMask]
        UsePass "HappyEngine/UberUI/Main/UBERUI"
    }
    FallBack Off
}
