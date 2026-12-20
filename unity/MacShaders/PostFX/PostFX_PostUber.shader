// Metal fullscreen-triangle replacement for PostFX/PostUber.
// Declares all official properties so HappyPostProcessPass never logs missing property warnings.
Shader "PostFX/PostUber"
{
    Properties
    {
        _Color ("Color", Color) = (1, 1, 1, 1)
        _MainTex ("MainTex", 2D) = "white" {}
        _BlitTex ("BlitTex", 2D) = "black" {}
        BLOOM_ON ("BLOOM_ON", Float) = 0
        _BloomMode ("_BloomMode", Float) = 0
        _BloomMaxIterations ("_BloomMaxIterations", Float) = 7
        _HighPerformance ("_HighPerformance", Float) = 0
        _BloomThreshold ("_BloomThreshold", Range(-1, 5)) = 1
        _BloomIntensity ("_BloomIntensity", Range(0, 8)) = 1
        _BloomScatter ("_BloomScatter", Range(0, 1)) = 0.7
        _ClampMax ("_ClampMax", Float) = 65472
        _Tint ("_Tint", Color) = (1, 1, 1, 1)
        _Bloom1Tint ("_Bloom1Tint", Range(0, 1)) = 0.345
        _Bloom2Tint ("_Bloom2Tint", Range(0, 1)) = 0.138
        _Bloom3Tint ("_Bloom3Tint", Range(0, 1)) = 0.1176
        _Bloom4Tint ("_Bloom4Tint", Range(0, 1)) = 0.066
        _Bloom5Tint ("_Bloom5Tint", Range(0, 1)) = 0.066
        LENSDIRT_ON ("LENSDIRT_ON", Float) = 0
        _LensDirt_Texture ("_LensDirt_Texture", 2D) = "black" {}
        _LensDirt_Intensity ("_LensDirt_Intensity", Float) = 0
        _HDR_GRADING ("_HDR_GRADING", Float) = 1
        VIGNETTE_ON ("VIGNETTE_ON", Float) = 0
        _VignetteColor ("_VignetteColor", Color) = (0, 0, 0, 1)
        _VignetteCenter ("_VignetteCenter", Vector) = (0.5, 0.5, 0, 0)
        _VignetteIntensity ("_VignetteIntensity", Range(0, 1)) = 0.5
        _VignetteSmoothness ("_VignetteSmoothness", Range(0, 1)) = 0.33
        _Vignette_Rounded ("_Vignette_Rounded", Float) = 0
        DOF_ON ("DOF_ON", Float) = 0
        _DOFMode ("_DOFMode", Float) = 0
        _FarStart ("_FarStart", Float) = 10
        _FarEnd ("_FarEnd", Float) = 20
        _MaxRadius ("_MaxRadius", Range(0, 5)) = 1
        _FocalDistance ("_FocalDistance", Float) = 10
        _BlurIntensity ("_BlurIntensity", Float) = 0.5
        _NearBlurScale ("_NearBlurScale", Float) = 1
        _FarBlurScale ("_FarBlurScale", Float) = 1
        _BlurSize ("_BlurSize", Float) = 1
        _DownSample ("_DownSample", Float) = 1
        _SampleScale ("_SampleScale", Float) = 1
        _Debug ("_Debug", Float) = 0
        _IrisBlur ("_IrisBlur", Vector) = (1, 1, 0.5, 0.25)
        _irisBlurOffsetTilling ("_irisBlurOffsetTilling", Vector) = (0.5, 0.5, 1, 1)
        _IrisIsDirty ("_IrisIsDirty", Float) = 1
        _IrisHighPerformance ("_IrisHighPerformance", Float) = 0
        _FocalLength ("_FocalLength", Range(1, 500)) = 100
        _Aperture ("_Aperture", Range(0.01, 1)) = 0.1
        _BladeCount ("_BladeCount", Float) = 5
        _BladeCurvature ("_BladeCurvature", Range(0, 1)) = 1
        _BladeRotation ("_BladeRotation", Range(-180, 180)) = 0
        CA_ON ("CA_ON", Float) = 0
        _CAIntensity ("_CAIntensity", Range(0, 2)) = 1
        AA_ON ("AA_ON", Float) = 0
        _AAMode ("_AAMode", Float) = 0
        RIM_ON ("RIM_ON", Float) = 0
        _ThicknessX ("_ThicknessX", Range(0, 0.1)) = 0.05
        _ThicknessY ("_ThicknessY", Range(0, 0.1)) = 0
        _MaxThickness ("_MaxThickness", Float) = 0.1
        _RimIntensity ("_RimIntensity", Range(0, 1)) = 0.5
        _RimLerpValue ("_RimLerpValue", Range(0, 1)) = 1
        _RimDistance ("_RimDistance", Float) = 1
        _RimColor ("_RimColor", Color) = (1, 1, 1, 0)
        MONTIONBLUR_ON ("MONTIONBLUR_ON", Float) = 0
        _MBMode ("_MBMode", Float) = 0
        _MBIntensity ("_MBIntensity", Range(0, 1)) = 0
        _MBClamp ("_MBClamp", Range(0, 0.2)) = 0.05
        PANINI_ON ("PANINI_ON", Float) = 0
        _PaniniDistance ("_PaniniDistance", Range(0, 1)) = 0
        _CropToFit ("_CropToFit", Range(0, 1)) = 1
        LENSDISTORTION_ON ("LENSDISTORTION_ON", Float) = 0
        _LDIntensity ("_LDIntensity", Range(-1, 1)) = 0
        _XMultiplier ("_XMultiplier", Range(0, 1)) = 1
        _YMultiplier ("_YMultiplier", Range(0, 1)) = 1
        _LDCenter ("_LDCenter", Vector) = (0.5, 0.5, 0, 0)
        _LDScale ("_LDScale", Range(0, 5)) = 1
        FILMGRAIN_ON ("FILMGRAIN_ON", Float) = 0
        _Type ("_Type", Float) = 0
        _FGIntensity ("_FGIntensity", Range(0, 1)) = 0
        _Response ("_Response", Range(0, 1)) = 1
        STOPNAN_ON ("STOPNAN_ON", Float) = 0
        DITHERING_ON ("DITHERING_ON", Float) = 0
        RADIALBLUR_ON ("RADIALBLUR_ON", Float) = 0
        _RadialBlurRange ("_RadialBlurRange", Float) = 8.9
        _LoopCount ("_LoopCount", Range(1, 7)) = 3
        _RBWorldPos ("_RBWorldPos", Vector) = (0, 0, 0, 0)
        _DownSampleFactor ("_DownSampleFactor", Float) = 1
    }
    SubShader
    {
        Tags { "RenderType"="Opaque" "RenderPipeline"="UniversalPipeline" }
        LOD 100
        ZTest Always ZWrite Off Cull Off

        Pass
        {
            Name "Uber"
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"

            sampler2D _BlitTex; float4 _BlitTex_TexelSize;
            sampler2D _BlitTexture; float4 _BlitTexture_TexelSize;
            sampler2D _MainTex; float4 _MainTex_TexelSize;
            sampler2D _Bloom_Texture; float4 _Bloom_Texture_TexelSize;
            float4 _BlitScaleBias;
            float4 _Color;
            float4 _Tint;
            float BLOOM_ON;
            float _BloomIntensity;
            float VIGNETTE_ON;
            float4 _VignetteColor;
            float4 _VignetteCenter;
            float _VignetteIntensity;
            float _VignetteSmoothness;

            struct v2f
            {
                float4 pos : SV_POSITION;
                float2 uv : TEXCOORD0;
            };

            v2f vert(uint vertexID : SV_VertexID)
            {
                v2f o;
                float2 uv = float2((vertexID << 1) & 2, vertexID & 2);
                o.pos = float4(uv * 2.0 - 1.0, 0.0, 1.0);
                #if UNITY_UV_STARTS_AT_TOP
                uv.y = 1.0 - uv.y;
                #endif
                float4 sb = (abs(_BlitScaleBias.x) > 1e-5 || abs(_BlitScaleBias.y) > 1e-5) ? _BlitScaleBias : float4(1.0, 1.0, 0.0, 0.0);
                o.uv = uv * sb.xy + sb.zw;
                return o;
            }

            float4 frag(v2f i) : SV_Target
            {
                float4 col = float4(0.0, 0.0, 0.0, 1.0);
                if (_BlitTex_TexelSize.z >= 16.0) col = tex2D(_BlitTex, i.uv);
                else if (_BlitTexture_TexelSize.z >= 16.0) col = tex2D(_BlitTexture, i.uv);
                else if (_MainTex_TexelSize.z >= 16.0) col = tex2D(_MainTex, i.uv);

                if (BLOOM_ON > 0.5 && _Bloom_Texture_TexelSize.z >= 16.0 && _BloomIntensity > 1e-4)
                {
                    float3 tint = (dot(_Tint.rgb, _Tint.rgb) > 1e-4) ? _Tint.rgb : float3(1.0, 1.0, 1.0);
                    col.rgb += tex2D(_Bloom_Texture, i.uv).rgb * _BloomIntensity * tint;
                }
                if (dot(_Color.rgb, _Color.rgb) > 1e-4)
                {
                    col.rgb *= _Color.rgb;
                }
                if (VIGNETTE_ON > 0.5 && _VignetteIntensity > 1e-4)
                {
                    float2 center = (dot(_VignetteCenter.xy, _VignetteCenter.xy) > 1e-5) ? _VignetteCenter.xy : float2(0.5, 0.5);
                    float d = length(i.uv - center) * 2.0;
                    float sm = max(_VignetteSmoothness, 0.01);
                    float vf = smoothstep(1.0 - sm, 1.0 + sm, d) * saturate(_VignetteIntensity);
                    col.rgb = lerp(col.rgb, _VignetteColor.rgb, vf);
                }
                return col;
            }
            ENDCG
        }
    }
    FallBack Off
}
