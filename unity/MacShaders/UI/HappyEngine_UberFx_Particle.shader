// Reconstructed for macOS Metal from official DXBC (HappyEngine/UberFx/Particle,
// b27aef35c2b67c45.bundle). Preserves dynamic blend/cull/ztest/zwrite/stencil
// render states, channel selectors, UV rotation/pan/polar, mask 1 & 2, distort,
// dissolve, and rim lighting so additive/masked UI and 3D VFX render faithfully.
Shader "HappyEngine/UberFx/Particle"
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

        _Use_Shear ("Use Shear", Float) = 0
        _DropdownIndex ("Dropdown Index", Float) = 0
        _UsedDropdown ("Used Dropdown", Float) = 0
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
        Pass
        {
            Name "UBERFX"
            Stencil
            {
                Ref [_StencilRef]
                Comp [_StencilComp]
                Pass [_StencilOp]
            }
            Cull [_cull]
            ZTest [_zTest]
            ZWrite [_zWrite]
            Blend [_SrcBlend] [_DstBlend], [_srcAlphaBlend] [_dstAlphaBlend]

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fog
            #include "UnityCG.cginc"

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                float4 color : COLOR;
                float4 uv0 : TEXCOORD0;
                float4 uv1 : TEXCOORD1;
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                float2 uv : TEXCOORD0;
                float4 color : COLOR;
                float3 normalWS : TEXCOORD1;
                float3 viewDirWS : TEXCOORD2;
                float4 custom : TEXCOORD3;
                UNITY_FOG_COORDS(4)
            };

            sampler2D _MainTex; float4 _MainTex_ST;
            sampler2D _MaskTex; float4 _MaskTex_ST;
            sampler2D _MaskTex2; float4 _MaskTex2_ST;
            sampler2D _DistortTex; float4 _DistortTex_ST;
            sampler2D _DissolveTex; float4 _DissolveTex_ST;

            float4 _Color;
            float4 _BaseColor;
            float4 _MaskTexColor;
            float4 _MaskTexColor2;
            float4 _DissolveColor;
            float4 _RimColor;
            float4 _PolarMainTiling;

            float _Alpha;
            float _MainTex_Channel;
            float _MainTex_Clamp;
            float _UV_Polar_Main;
            float _UVRot;
            float _UV_Speed_Rot;
            float _MainTexAngle;
            float _UV_Speed_U_Main;
            float _UV_Speed_V_Main;

            float _USE_MASK;
            float _MaskTex_Channel;
            float _MaskTex_Clamp;
            float _UV_Polar_MASK;
            float _UVRot_Mask;
            float _MaskTexAngle;
            float _MaskTexRotSpeed;
            float _UV_Speed_U_Mask;
            float _UV_Speed_V_Mask;
            float _DistortStrengthMask;

            float _USE_MASK2;
            float _MaskTex_Channel2;
            float _MaskTex_Clamp2;
            float _UV_Polar_MASK2;
            float _UVRot_Mask2;
            float _MaskTexAngle2;
            float _MaskTexRotSpeed2;
            float _UV_Speed_U_Mask2;
            float _UV_Speed_V_Mask2;
            float _DistortStrengthMask2;

            float _Toggle_USE_DISTORT_ON;
            float _DistortTex_Channel;
            float _DistortTex_Clamp;
            float _UV_Polar_Distort;
            float _DistortStrength;
            float _DistortTex_Speed_U;
            float _DistortTex_Speed_V;
            float _UVRot_DistortTex;
            float _DistortTexRotSpeed;

            float _Toggle_Use_DISSOLVE_ON;
            float _DissolveAlpha;
            float _Toggle_Use_Dissolve_UV_Rot_ON;
            float _DissolveTexAngle;
            float _UV_Speed_U_Dissolve;
            float _UV_Speed_V_Dissolve;
            float _UV_Polar_Dissolve;
            float _DissolveTex_Channel;
            float _DissolveTex_Clamp;
            float _DissolveDistortStrength;
            float _DissolveWidth;
            float _DissolveSmooth;
            float _DissolveStrength;

            float _Toggle_USE_RIM_ON;
            float _RimPower;
            float _RimRevert;
            float _RimAlpha;
            float _NONUSE_FOG;

            inline float2 FxPolar(float2 uv)
            {
                float2 d = uv - 0.5;
                return float2(length(d) * 2.0, frac(atan2(d.y, d.x) * 0.15915494 + 0.5));
            }

            inline float2 FxRot(float2 uv, float angle01, float speed)
            {
                float a = (angle01 + speed * _Time.y) * 6.2831853;
                float s, c;
                sincos(a, s, c);
                float2 d = uv - 0.5;
                return float2(d.x * c - d.y * s, d.x * s + d.y * c) + 0.5;
            }

            inline float FxChannel(float4 c, float ch)
            {
                int idx = (int)round(ch);
                if (idx <= 0) return c.r;
                if (idx == 1) return c.g;
                if (idx == 2) return c.b;
                return c.a;
            }

            v2f vert(appdata v)
            {
                v2f o;
                o.pos = UnityObjectToClipPos(v.vertex);
                o.uv = v.uv0.xy;
                o.color = v.color;
                o.normalWS = UnityObjectToWorldNormal(v.normal);
                o.viewDirWS = WorldSpaceViewDir(v.vertex);
                o.custom = float4(v.uv0.zw, v.uv1.xy);
                UNITY_TRANSFER_FOG(o, o.pos);
                return o;
            }

            float4 frag(v2f i) : SV_Target
            {
                float2 baseUV = i.uv;
                float2 distort = float2(0.0, 0.0);

                if (_Toggle_USE_DISTORT_ON > 0.5)
                {
                    float2 dUV = (_UV_Polar_Distort > 0.5) ? FxPolar(baseUV) : baseUV;
                    if (_UVRot_DistortTex > 0.5) dUV = FxRot(dUV, _DistortTexRotSpeed, 0.0);
                    dUV = dUV * _DistortTex_ST.xy + _DistortTex_ST.zw + float2(_DistortTex_Speed_U, _DistortTex_Speed_V) * _Time.y;
                    if (_DistortTex_Clamp >= 1.0) dUV = saturate(dUV);
                    float dVal = FxChannel(tex2D(_DistortTex, dUV), _DistortTex_Channel) - 0.5;
                    distort = float2(dVal, dVal);
                }

                float2 mUV = (_UV_Polar_Main > 0.5) ? (FxPolar(baseUV) * _PolarMainTiling.xy + _PolarMainTiling.zw) : baseUV;
                mUV += distort * _DistortStrength;
                if (_UVRot > 0.5) mUV = FxRot(mUV, _MainTexAngle, _UV_Speed_Rot);
                mUV = mUV * _MainTex_ST.xy + _MainTex_ST.zw + float2(_UV_Speed_U_Main, _UV_Speed_V_Main) * _Time.y;
                if (_MainTex_Clamp >= 1.0) mUV = saturate(mUV);
                float4 mainSample = tex2D(_MainTex, mUV);
                float4 col = mainSample;
                if (_MainTex_Channel >= 1.0)
                {
                    float ch = FxChannel(mainSample, _MainTex_Channel - 1.0);
                    col = float4(ch, ch, ch, ch);
                }
                col *= _Color * _BaseColor * i.color;
                col.a *= _Alpha;

                if (_USE_MASK > 0.5)
                {
                    float2 mkUV = (_UV_Polar_MASK > 0.5) ? FxPolar(baseUV) : baseUV;
                    mkUV += distort * _DistortStrengthMask;
                    if (_UVRot_Mask > 0.5) mkUV = FxRot(mkUV, _MaskTexAngle, _MaskTexRotSpeed);
                    mkUV = mkUV * _MaskTex_ST.xy + _MaskTex_ST.zw + float2(_UV_Speed_U_Mask, _UV_Speed_V_Mask) * _Time.y;
                    if (_MaskTex_Clamp >= 1.0) mkUV = saturate(mkUV);
                    float4 ms = tex2D(_MaskTex, mkUV) * _MaskTexColor;
                    col.rgb *= _MaskTexColor.rgb;
                    col.a *= FxChannel(ms, _MaskTex_Channel);
                }

                if (_USE_MASK2 > 0.5)
                {
                    float2 mk2UV = (_UV_Polar_MASK2 > 0.5) ? FxPolar(baseUV) : baseUV;
                    mk2UV += distort * _DistortStrengthMask2;
                    if (_UVRot_Mask2 > 0.5) mk2UV = FxRot(mk2UV, _MaskTexAngle2, _MaskTexRotSpeed2);
                    mk2UV = mk2UV * _MaskTex2_ST.xy + _MaskTex2_ST.zw + float2(_UV_Speed_U_Mask2, _UV_Speed_V_Mask2) * _Time.y;
                    if (_MaskTex_Clamp2 >= 1.0) mk2UV = saturate(mk2UV);
                    float4 ms2 = tex2D(_MaskTex2, mk2UV) * _MaskTexColor2;
                    col.rgb *= _MaskTexColor2.rgb;
                    col.a *= FxChannel(ms2, _MaskTex_Channel2);
                }

                if (_Toggle_Use_DISSOLVE_ON > 0.5)
                {
                    float2 dsUV = (_UV_Polar_Dissolve > 0.5) ? FxPolar(baseUV) : baseUV;
                    dsUV += distort * _DissolveDistortStrength;
                    if (_Toggle_Use_Dissolve_UV_Rot_ON > 0.5) dsUV = FxRot(dsUV, _DissolveTexAngle, 0.0);
                    dsUV = dsUV * _DissolveTex_ST.xy + _DissolveTex_ST.zw + float2(_UV_Speed_U_Dissolve, _UV_Speed_V_Dissolve) * _Time.y;
                    if (_DissolveTex_Clamp >= 1.0) dsUV = saturate(dsUV);
                    float dVal = FxChannel(tex2D(_DissolveTex, dsUV), _DissolveTex_Channel);
                    float threshold = (_DissolveAlpha > 0.5) ? (1.0 - i.color.a) : _DissolveStrength;
                    float edge = saturate((dVal - threshold) / max(_DissolveWidth, 1e-4));
                    float mask = smoothstep(0.0, max(1.0 / max(_DissolveSmooth, 1.0), 1e-3), dVal - threshold);
                    col.rgb = lerp(_DissolveColor.rgb, col.rgb, edge);
                    col.a *= mask;
                }

                if (_Toggle_USE_RIM_ON > 0.5)
                {
                    float ndv = abs(dot(normalize(i.normalWS), normalize(i.viewDirWS)));
                    float rim = pow(saturate(1.0 - ndv), max(_RimPower, 0.01));
                    if (_RimRevert > 0.5) rim = 1.0 - rim;
                    col.rgb += rim * _RimColor.rgb;
                    if (_RimAlpha > 0.5) col.a *= rim;
                }

                if (_NONUSE_FOG < 0.5)
                {
                    UNITY_APPLY_FOG(i.fogCoord, col);
                }
                return col;
            }
            ENDCG
        }
    }
    FallBack Off
}
