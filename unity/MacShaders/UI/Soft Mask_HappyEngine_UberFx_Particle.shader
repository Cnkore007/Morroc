// Reconstructed for macOS Metal (Soft Mask/HappyEngine/UberFx/Particle).
Shader "Soft Mask/HappyEngine/UberFx/Particle"
{
    Properties
    {
        _Toggle_USE_DECAL_ON ("Use Decal", Float) = 0
        _EdgeStretchPrevent ("Edge Stretch Prevent", Range(0, 1)) = 0
        _Toggle_USE_SOFTPARTICLE_ON ("Use Soft Particle", Float) = 0
        _Use_SoftParticle ("Soft Particle Mode", Float) = 0
        [HDR] _SoftFadeColor ("Soft Fade Color", Color) = (0, 0, 0, 1)
        _SoftFade ("Soft Fade", Range(0, 100)) = 1
        _UV_Polar_Main ("Polar Main", Float) = 0
        _PolarMainTiling ("Polar Main Tiling", Vector) = (1, 1, 0, 0)
        _UVRot ("UV Rot Main", Float) = 0
        _UV_Speed_Rot ("UV Rot Speed", Float) = 0
        _MainTexAngle ("Main Angle", Range(0, 1)) = 0
        _UV_Speed_U_Main ("Main Speed U", Float) = 0
        _UV_Speed_V_Main ("Main Speed V", Float) = 0
        [HDR] _Color ("Color", Color) = (1, 1, 1, 1)
        _Use_ScreenTex ("Use Screen Tex", Float) = 0
        _MainTex ("Main Tex", 2D) = "white" {}
        _MainTex_Channel ("Main Channel", Float) = 0
        _MainTex_Clamp ("Main Clamp", Float) = 0
        _Alpha ("Alpha", Range(0, 5)) = 1
        _Show_In_SceneRange ("Show In Scene Range", Float) = 0
        _LocalToggle_FX_Height ("FX Height", Float) = 1
        _USE_MASK ("Use Mask", Float) = 0
        _UVRot_Mask ("UV Rot Mask", Float) = 0
        _MaskTexAngle ("Mask Angle", Range(0, 1)) = 0
        _MaskTexRotSpeed ("Mask Rot Speed", Float) = 0
        _UV_Speed_U_Mask ("Mask Speed U", Float) = 0
        _UV_Speed_V_Mask ("Mask Speed V", Float) = 0
        _DistortStrengthMask ("Mask Distort Strength", Float) = 0
        [HDR] _MaskTexColor ("Mask Color", Color) = (1, 1, 1, 1)
        _MaskTex ("Mask Tex", 2D) = "white" {}
        _UV_Polar_MASK ("Polar Mask", Float) = 0
        _MaskTex_Channel ("Mask Channel", Float) = 0
        _MaskTex_Clamp ("Mask Clamp", Float) = 0
        _USE_MASK2 ("Use Mask2", Float) = 0
        _UVRot_Mask2 ("UV Rot Mask2", Float) = 0
        _MaskTexAngle2 ("Mask2 Angle", Range(0, 1)) = 0
        _MaskTexRotSpeed2 ("Mask2 Rot Speed", Float) = 0
        _UV_Speed_U_Mask2 ("Mask2 Speed U", Float) = 0
        _UV_Speed_V_Mask2 ("Mask2 Speed V", Float) = 0
        _DistortStrengthMask2 ("Mask2 Distort Strength", Float) = 0
        [HDR] _MaskTexColor2 ("Mask2 Color", Color) = (1, 1, 1, 1)
        _MaskTex2 ("Mask Tex2", 2D) = "white" {}
        _UV_Polar_MASK2 ("Polar Mask2", Float) = 0
        _MaskTex_Channel2 ("Mask2 Channel", Float) = 0
        _MaskTex_Clamp2 ("Mask2 Clamp", Float) = 0
        _Toggle_USE_DISTORT_ON ("Use Distort", Float) = 0
        _DistortTex ("Distort Tex", 2D) = "white" {}
        _UV_Polar_Distort ("Polar Distort", Float) = 0
        _DistortTex_Channel ("Distort Channel", Float) = 0
        _DistortTex_Clamp ("Distort Clamp", Float) = 0
        _Toggle_Use_Distort_Intencity_On ("Use Distort Intensity", Float) = 1
        _DistortStrength ("Distort Strength", Range(0, 5)) = 0
        _DistortTex_Speed_U ("Distort Speed U", Float) = 0
        _DistortTex_Speed_V ("Distort Speed V", Float) = 0
        _UVRot_DistortTex ("UV Rot Distort", Float) = 0
        _DistortTexRotSpeed ("Distort Rot Angle", Range(0, 1)) = 0
        _DistortTransitionAxis ("Distort Transition Axis", Float) = 3
        _DistortTransitionPoint ("Distort Transition Point", Float) = 0.5
        _Toggle_Use_VTF_On ("Use VTF", Float) = 0
        _VTF_Texture ("VTF Tex", 2D) = "white" {}
        _VTF_Intencity ("VTF Intensity", Float) = 1
        _Toggle_Use_DISSOLVE_ON ("Use Dissolve", Float) = 0
        _DissolveDirection ("Dissolve Direction", Float) = 0
        _DissolveDirectionThreshold1 ("Dissolve Dir Min", Range(-2, 2)) = 0
        _DissolveDirectionThreshold2 ("Dissolve Dir Max", Range(-2, 2)) = 0
        _DissolveAlpha ("Dissolve By Alpha", Float) = 0
        _Toggle_Use_Dissolve_UV_Rot_ON ("UV Rot Dissolve", Float) = 0
        _DissolveTexAngle ("Dissolve Angle", Range(0, 1)) = 0
        _UV_Speed_U_Dissolve ("Dissolve Speed U", Float) = 0
        _UV_Speed_V_Dissolve ("Dissolve Speed V", Float) = 0
        _DissolveTex ("Dissolve Tex", 2D) = "white" {}
        _UV_Polar_Dissolve ("Polar Dissolve", Float) = 0
        _DissolveTex_Channel ("Dissolve Channel", Float) = 0
        _DissolveTex_Clamp ("Dissolve Clamp", Float) = 0
        _DissolveDistortStrength ("Dissolve Distort Strength", Range(0, 5)) = 0
        [HDR] _DissolveColor ("Dissolve Edge Color", Color) = (1, 1, 1, 1)
        _DissolveWidth ("Dissolve Width", Range(0, 0.5)) = 0
        _DissolveSmooth ("Dissolve Smooth", Range(0, 50)) = 0
        _Toggle_Use_DissolveStrength_on ("Use Dissolve Strength", Float) = 1
        _DissolveStrength ("Dissolve Strength", Float) = 0
        _Toggle_USE_RIM_ON ("Use Rim", Float) = 0
        [HDR] _RimColor ("Rim Color", Color) = (1, 1, 1, 1)
        _RimPower ("Rim Power", Range(0, 10)) = 1
        _RimRevert ("Rim Revert", Float) = 0
        _RimAlpha ("Rim Alpha", Float) = 0
        [Enum(Off,0,On,1)] _zWrite ("ZWrite", Float) = 0
        [Enum(UnityEngine.Rendering.CompareFunction)] _zTest ("ZTest", Float) = 4
        [Enum(UnityEngine.Rendering.CullMode)] _cull ("Cull Mode", Float) = 2
        [Enum(UnityEngine.Rendering.BlendMode)] _SrcBlend ("Src Blend Mode", Float) = 5
        [Enum(UnityEngine.Rendering.BlendMode)] _DstBlend ("Dst Blend Mode", Float) = 10
        [Enum(UnityEngine.Rendering.BlendMode)] _srcAlphaBlend ("Src Alpha Blend Mode", Float) = 5
        [Enum(UnityEngine.Rendering.BlendMode)] _dstAlphaBlend ("Dst Alpha Blend Mode", Float) = 10
        _StencilRef ("Stencil Ref", Float) = 0
        _StencilComp ("Stencil Comp", Float) = 4
        _StencilOp ("Stencil Op", Float) = 0
        _NONUSE_FOG ("Ignore Fog", Float) = 0
        _BaseColor ("Base Color", Color) = (1, 1, 1, 1)
    }
    SubShader
    {
        Tags
        {
            "Queue"="Transparent"
            "RenderType"="Transparent"
            "IgnoreProjector"="True"
            "PreviewType"="Plane"
            "RenderPipeline"="UniversalPipeline"
            "UniversalMaterialType"="Unlit"
        }
        LOD 200
        UsePass "HappyEngine/UberFx/Particle/UBERFX"
    }
    FallBack Off
}
