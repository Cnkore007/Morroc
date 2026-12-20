// Metal replacement for PostFX/LutBuilder (2 passes, all 21 official properties).
// Emits an identity LUT strip so HappyPostProcessPass avoids invalid pass warnings.
Shader "PostFX/LutBuilder"
{
    Properties
    {
        _Color ("Color", Color) = (1, 1, 1, 1)
        COLORGRADING_ON ("COLORGRADING_ON", Float) = 0
        _LUTID ("_LUTID", Float) = -1
        _IsDirty ("_IsDirty", Float) = 1
        _ColorBalanceP ("_ColorBalanceP", Vector) = (0, 0, 0, 0)
        _ColorFilterP ("_ColorFilterP", Color) = (1, 1, 1, 1)
        _ChannelMixerRedP ("_ChannelMixerRedP", Vector) = (100, 0, 0, 0)
        _ChannelMixerGreenP ("_ChannelMixerGreenP", Vector) = (0, 100, 0, 0)
        _ChannelMixerBlueP ("_ChannelMixerBlueP", Vector) = (0, 0, 100, 0)
        _HueSatConP ("_HueSatConP", Vector) = (0, 0, 0, 0)
        _LiftP ("_LiftP", Color) = (1, 1, 1, 0)
        _GammaP ("_GammaP", Color) = (1, 1, 1, 0)
        _GainP ("_GainP", Color) = (1, 1, 1, 0)
        _ShadowsP ("_ShadowsP", Color) = (1, 1, 1, 0)
        _MidtonesP ("_MidtonesP", Color) = (1, 1, 1, 0)
        _HighlightsP ("_HighlightsP", Color) = (1, 1, 1, 0)
        _ShaHiLimitsP ("_ShaHiLimitsP", Vector) = (0, 0.3, 0.55, 1)
        _SplitShadowsP ("_SplitShadowsP", Color) = (0.5, 0.5, 0.5, 0)
        _SplitHighlightsP ("_SplitHighlightsP", Color) = (0.5, 0.5, 0.5, 0)
        _SplitBalanceP ("_SplitBalanceP", Range(-100, 100)) = 0
        _TonemappingModeP ("_TonemappingModeP", Float) = 0
    }

    CGINCLUDE
    #include "UnityCG.cginc"

    float4 _Lut_Params;

    struct v2f
    {
        float4 pos : SV_POSITION;
        float2 uv : TEXCOORD0;
    };

    v2f vert_lut(uint vertexID : SV_VertexID)
    {
        v2f o;
        float2 uv = float2((vertexID << 1) & 2, vertexID & 2);
        o.pos = float4(uv * 2.0 - 1.0, 0.0, 1.0);
        o.uv = uv;
        return o;
    }

    float4 frag_lut(v2f i) : SV_Target
    {
        float size = (_Lut_Params.x > 1.0) ? _Lut_Params.x : 32.0;
        float b = floor(i.uv.x * size) / max(size - 1.0, 1.0);
        float r = frac(i.uv.x * size);
        float g = i.uv.y;
        return float4(saturate(float3(r, g, b)), 1.0);
    }
    ENDCG

    SubShader
    {
        Tags { "RenderType"="Opaque" "RenderPipeline"="UniversalPipeline" }
        LOD 100
        ZTest Always ZWrite Off Cull Off

        Pass
        {
            Name "LutBuilderLDR"
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_lut
            #pragma fragment frag_lut
            ENDCG
        }
        Pass
        {
            Name "LutBuilderHDR"
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_lut
            #pragma fragment frag_lut
            ENDCG
        }
    }
    FallBack Off
}
