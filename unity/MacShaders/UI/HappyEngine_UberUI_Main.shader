// Reconstructed for macOS Metal from official DXBC (HappyEngine/UberUI/Main,
// b27aef35c2b67c45.bundle). Preserves all 108 material properties, exact
// uniform branches (Distort, DistortGradient, MainTex, Mask1, Mask2, Dissolve,
// DissolveGradient), polar/rotation/panner/clamp/channel transforms, dynamic
// blend/cull/stencil/colormask states, and UNITY_UI_CLIP_RECT soft clipping.
Shader "HappyEngine/UberUI/Main"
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

        Pass
        {
            Name "UBERUI"
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_local _ UNITY_UI_CLIP_RECT
            #include "UnityCG.cginc"

            struct appdata
            {
                float4 vertex : POSITION;
                float4 uv0 : TEXCOORD0;
                float4 uv1 : TEXCOORD1;
                float2 uv2 : TEXCOORD2;
                float4 color : COLOR;
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                float4 uv : TEXCOORD0;
                #ifdef UNITY_UI_CLIP_RECT
                float4 mask : TEXCOORD4;
                #endif
                float4 color : TEXCOORD5;
                float4 custom1 : TEXCOORD6;
                float4 custom2 : TEXCOORD7;
            };

            sampler2D _MainTex;
            sampler2D _MaskTex;
            sampler2D _MaskTex2;
            sampler2D _DistortTex;
            sampler2D _DistortGradientTex;
            sampler2D _DissolveTex;
            sampler2D _DissolveGradientTex;

            float _Main_Is_Polar;
            float2 _Main_Tilling;
            float2 _Main_Offset;
            float2 _Main_Center;
            float2 _Main_Panner;
            float _Main_Rotation;
            float2 _Main_Anchor;
            float _Main_Rotation_Speed;
            float _Main_Intensity;
            float _MainTex_Channel;
            float _MainTex_Clamp;
            float _MainTexCustom;

            float _USE_MASK;
            float _MaskTex_Channel;
            float _MaskTex_Clamp;
            float _MaskIsDistort;
            float _Mask_Is_Polar;
            float2 _Mask_Tilling;
            float2 _Mask_Offset;
            float2 _Mask_Center;
            float2 _Mask_Panner;
            float _Mask_Rotation;
            float2 _Mask_Anchor;
            float _Mask_Rotation_Speed;
            float _Mask_Intensity;

            float _USE_MASK2;
            float _MaskTex_Channel2;
            float _MaskTex_Clamp2;
            float _MaskIsDistort2;
            float _MaskTexCustom2;
            float _Mask_Is_Polar2;
            float2 _Mask_Tilling2;
            float2 _Mask_Offset2;
            float2 _Mask_Center2;
            float2 _Mask_Panner2;
            float _Mask_Rotation2;
            float2 _Mask_Anchor2;
            float _Mask_Rotation_Speed2;
            float _Mask_Intensity2;

            float _USE_DISTORT;
            float _DistortTex_Clamp;
            float _DistortTex_Channel;
            float _DistortStrength;
            float _DistortIsEnableX;
            float _DistortIsEnableY;
            float _Distort_Is_Polar;
            float2 _Distort_Tilling;
            float2 _Distort_Offset;
            float2 _Distort_Center;
            float2 _Distort_Panner;
            float _Distort_Rotation;
            float2 _Distort_Anchor;
            float _Distort_Rotation_Speed;

            float _USE_DISTORT_GRADIENT;
            float _DistortGradient_Intensity;
            float _DistortGradientTex_Channel;
            float _DistortGradient_Is_Polar;
            float _DistortGradientRotation;
            float2 _DistortGradientTilling;
            float2 _DistortGradientOffset;

            float _USE_DISSOLVE;
            float _DissolveTex_Channel;
            float _DissolveCustom;
            float _DissolveIsDistort;
            float _DoubleDissolveCustom;
            float4 _DissolveEdgeColor;
            float _DissolveStrength;
            float _DissolveWidth;
            float _DissolveSmooth;
            float _DissolveStrength2;
            float _DissolveWidth2;
            float _DissolveSmooth2;
            float _Dissolve_Is_Polar;
            float2 _Dissolve_Tilling;
            float2 _Dissolve_Offset;
            float2 _Dissolve_Center;
            float2 _Dissolve_Panner;
            float _Dissolve_Rotation;
            float2 _Dissolve_Anchor;
            float _Dissolve_Rotation_Speed;
            float _Dissolve_Intensity;
            float _DissolveTex_Clamp;

            float _USE_DISSOLVE_GRADIENT;
            float _DissolveTexGradient_Channel;
            float _DissolveGradient_Is_Polar;
            float _DissolveGradientRotation;
            float2 _DissolveGradientTilling;
            float _DissolveGradientIntensity;
            float2 _DissolveGradientOffset;
            float _DissolveGradientIsDistort;

            float4 _ClipRect;
            float _UIMaskSoftnessX;
            float _UIMaskSoftnessY;

            inline float2 ToPolar(float2 uv, float radialScale)
            {
                float2 d = uv - 0.5;
                float r = length(d) * radialScale;
                float a = frac(atan2(d.y, d.x) * 0.15915494 + 0.5);
                return float2(r, a);
            }

            inline float2 TransformLayerUV(
                float2 baseUV,
                float isPolar,
                float radialScale,
                float2 tiling,
                float2 offset,
                float2 center,
                float2 panner,
                float rot,
                float2 anchor,
                float rotSpeed,
                float doClamp)
            {
                float2 uv = (isPolar > 0.0) ? ToPolar(baseUV, radialScale) : baseUV;
                float angle = (rot + rotSpeed * _Time.x) * 6.2831853;
                float s, c;
                sincos(angle, s, c);
                float2 d = uv - anchor;
                uv = float2(d.x * c - d.y * s, d.x * s + d.y * c) + anchor;
                uv = (uv - center + 1.0) * tiling + panner * _Time.x + offset;
                if (doClamp >= 1.0) uv = saturate(uv);
                return uv;
            }

            inline float2 TransformGradUV(float2 uv, float rot, float2 tiling, float2 offset)
            {
                float angle = rot * 6.2831853;
                float s, c;
                sincos(angle, s, c);
                float2 d = uv - 0.5;
                uv = float2(d.x * c - d.y * s, d.x * s + d.y * c) + 0.5;
                return saturate(uv * tiling + offset);
            }

            inline float SelectChannel(float4 c, float ch)
            {
                int idx = (int)round(ch);
                if (idx <= 0) return c.r;
                if (idx == 1) return c.g;
                if (idx == 2) return c.b;
                return c.a;
            }

            inline float SafeSmooth(float e0, float e1, float x)
            {
                float d = e1 - e0;
                float t = (abs(d) > 1e-5) ? saturate((x - e0) / d) : step(e0, x);
                return t * t * (3.0 - 2.0 * t);
            }

            v2f vert(appdata v)
            {
                v2f o;
                o.uv = float4(v.uv0.xy, 0.0, 0.0);
                o.color = v.color;
                o.custom1 = float4(v.uv0.zw, v.uv1.xy);
                o.custom2 = float4(v.uv1.zw, v.uv2.xy);
                float4 clipPos = UnityObjectToClipPos(v.vertex);
                o.pos = clipPos;
                #ifdef UNITY_UI_CLIP_RECT
                float2 pixelSize = clipPos.w / max(abs(mul((float2x2)UNITY_MATRIX_P, _ScreenParams.xy)), float2(1e-5, 1e-5));
                float4 clampedRect = clamp(_ClipRect, -2e10, 2e10);
                o.mask = float4(
                    v.vertex.xy * 2.0 - clampedRect.xy - clampedRect.zw,
                    0.25 / (0.25 * float2(_UIMaskSoftnessX, _UIMaskSoftnessY) + abs(pixelSize.xy)));
                #endif
                return o;
            }

            float4 frag(v2f i) : SV_Target
            {
                float2 baseUV = i.uv.xy;
                float2 distortOffset = float2(0.0, 0.0);

                if (_USE_DISTORT != 0.0)
                {
                    float2 dPolar = ToPolar(baseUV, 2.0);
                    float2 dSrcUV = (_Distort_Is_Polar > 0.0) ? dPolar : baseUV;
                    float2 dUV = TransformLayerUV(
                        dSrcUV, 0.0, 2.0,
                        _Distort_Tilling, _Distort_Offset, _Distort_Center, _Distort_Panner,
                        _Distort_Rotation, _Distort_Anchor, _Distort_Rotation_Speed, _DistortTex_Clamp);
                    float distVal = SelectChannel(tex2D(_DistortTex, dUV), _DistortTex_Channel);
                    if (_USE_DISTORT_GRADIENT != 0.0)
                    {
                        float2 gSrc = (_DistortGradient_Is_Polar > 0.0) ? dPolar : baseUV;
                        float2 gUV = TransformGradUV(gSrc, _DistortGradientRotation, _DistortGradientTilling, _DistortGradientOffset);
                        float gVal = saturate(SelectChannel(tex2D(_DistortGradientTex, gUV), _DistortGradientTex_Channel) * _DistortGradient_Intensity);
                        distVal = lerp(0.5, distVal, gVal);
                    }
                    distortOffset = (distVal - 0.5) * float2(_DistortIsEnableX, _DistortIsEnableY);
                }

                float2 mainOff = lerp(_Main_Offset, i.custom1.xy, _MainTexCustom);
                float2 mainUV = TransformLayerUV(
                    baseUV + distortOffset * _DistortStrength, _Main_Is_Polar, 1.0,
                    _Main_Tilling, mainOff, _Main_Center, _Main_Panner,
                    _Main_Rotation, _Main_Anchor, _Main_Rotation_Speed, _MainTex_Clamp);
                float4 mainSample = tex2D(_MainTex, mainUV);
                float4 col = mainSample;
                if (_MainTex_Channel >= 1.0)
                {
                    float ch = SelectChannel(mainSample, _MainTex_Channel - 1.0);
                    col = float4(ch, ch, ch, ch);
                }
                col.rgb *= _Main_Intensity;

                if (_USE_MASK != 0.0)
                {
                    float2 maskUV = TransformLayerUV(
                        baseUV + distortOffset * _MaskIsDistort, _Mask_Is_Polar, 2.0,
                        _Mask_Tilling, _Mask_Offset, _Mask_Center, _Mask_Panner,
                        _Mask_Rotation, _Mask_Anchor, _Mask_Rotation_Speed, _MaskTex_Clamp);
                    float m = SelectChannel(tex2D(_MaskTex, maskUV), _MaskTex_Channel) * _Mask_Intensity;
                    col.a *= m;
                }

                if (_USE_MASK2 != 0.0)
                {
                    float2 m2Off = lerp(_Mask_Offset2, i.custom2.xy, _MaskTexCustom2);
                    float2 mask2UV = TransformLayerUV(
                        baseUV + distortOffset * _MaskIsDistort2, _Mask_Is_Polar2, 1.0,
                        _Mask_Tilling2, m2Off, _Mask_Center2, _Mask_Panner2,
                        _Mask_Rotation2, _Mask_Anchor2, _Mask_Rotation_Speed2, _MaskTex_Clamp2);
                    float m2 = SelectChannel(tex2D(_MaskTex2, mask2UV), _MaskTex_Channel2) * _Mask_Intensity2;
                    col.a *= m2;
                }

                if (_USE_DISSOLVE != 0.0)
                {
                    float2 disOff = lerp(_Dissolve_Offset, i.custom1.zw, _DissolveCustom);
                    float2 disUV = TransformLayerUV(
                        baseUV + distortOffset * _DissolveIsDistort, _Dissolve_Is_Polar, 1.0,
                        _Dissolve_Tilling, disOff, _Dissolve_Center, _Dissolve_Panner,
                        _Dissolve_Rotation, _Dissolve_Anchor, _Dissolve_Rotation_Speed, _DissolveTex_Clamp);
                    float disRaw = SelectChannel(tex2D(_DissolveTex, disUV), _DissolveTex_Channel);
                    float disVal = disRaw * _Dissolve_Intensity;
                    if (_USE_DISSOLVE_GRADIENT != 0.0)
                    {
                        float2 dgSrc = baseUV + distortOffset * _DissolveGradientIsDistort;
                        float2 dgPolar = ToPolar(dgSrc, 2.0);
                        float2 dgUV = TransformGradUV(
                            (_DissolveGradient_Is_Polar > 0.0) ? dgPolar : dgSrc,
                            _DissolveGradientRotation, _DissolveGradientTilling, _DissolveGradientOffset);
                        float dgRaw = SelectChannel(tex2D(_DissolveGradientTex, dgUV), _DissolveTexGradient_Channel);
                        float dgWeight = saturate(dgRaw * _DissolveGradientIntensity);
                        disVal = saturate(lerp(disVal, dgRaw, dgWeight));
                    }

                    float s1 = lerp(_DissolveStrength, i.custom2.z, _DoubleDissolveCustom);
                    float s2 = lerp(_DissolveStrength2, i.custom2.w, _DoubleDissolveCustom);
                    float lo1 = s1 - _DissolveWidth;
                    float hi1 = s1 + _DissolveWidth;
                    float outer1 = SafeSmooth(lo1, hi1, disVal);
                    float inner1 = SafeSmooth(lo1 - _DissolveSmooth, hi1 - _DissolveSmooth, disVal);

                    float invDis = 1.0 - disVal;
                    float lo2 = s2 - _DissolveWidth2;
                    float hi2 = s2 + _DissolveWidth2;
                    float outer2 = SafeSmooth(lo2, hi2, invDis);
                    float inner2 = SafeSmooth(lo2 - _DissolveSmooth2, hi2 - _DissolveSmooth2, invDis);

                    float alphaMul = inner1 * inner2;
                    float edge = alphaMul * (1.0 - outer1 * outer2);
                    col.rgb += edge * _DissolveEdgeColor.rgb;
                    col.a *= alphaMul;
                }

                #ifdef UNITY_UI_CLIP_RECT
                float2 inside = saturate(((_ClipRect.zw - _ClipRect.xy) - abs(i.mask.xy)) * i.mask.zw);
                col.a *= inside.x * inside.y;
                #endif

                return col * i.color;
            }
            ENDCG
        }
    }
    FallBack Off
}
