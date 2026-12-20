// Reconstructed for macOS Metal from official DXBC (Happyengine/HUD/HudUberSDF,
// b27aef35c2b67c45.bundle) and HUDUber.MeshUIFontHelper / HUDUber.Image.
// Handles both dynamic Texture2DArray sprites (TEXCOORD0.w < 0) and multi-atlas
// SDF text (TEXCOORD0.z = font atlas index 0..7, TEXCOORD0.w = SDF config index).
// Outputs premultiplied alpha to match official Blend One OneMinusSrcAlpha.
Shader "Happyengine/HUD/HudUberSDF"
{
    Properties
    {
        _SpriteTex ("Sprite Texture", 2DArray) = "white" {}
        _FaceTex ("Face Texture", 2D) = "white" {}
        _FaceUVSpeedX ("Face UV Speed X", Range(-5, 5)) = 0
        _FaceUVSpeedY ("Face UV Speed Y", Range(-5, 5)) = 0
        _FaceColor ("Face Color", Color) = (1,1,1,1)
        _FaceDilate ("Face Dilate", Range(-1, 1)) = 0
        _OutlineColor ("Outline Color", Color) = (0,0,0,1)
        _OutlineTex ("Outline Texture", 2D) = "white" {}
        _OutlineUVSpeedX ("Outline UV Speed X", Range(-5, 5)) = 0
        _OutlineUVSpeedY ("Outline UV Speed Y", Range(-5, 5)) = 0
        _OutlineWidth ("Outline Thickness", Range(0, 1)) = 0
        _OutlineSoftness ("Outline Softness", Range(0, 1)) = 0
        _Bevel ("Bevel", Range(0, 1)) = 0.5
        _BevelOffset ("Bevel Offset", Range(-0.5, 0.5)) = 0
        _BevelWidth ("Bevel Width", Range(-0.5, 0.5)) = 0
        _BevelClamp ("Bevel Clamp", Range(0, 1)) = 0
        _BevelRoundness ("Bevel Roundness", Range(0, 1)) = 0
        _LightAngle ("Light Angle", Range(0, 6.28319)) = 3.14159
        _SpecularColor ("Specular", Color) = (1,1,1,1)
        _SpecularPower ("Specular", Range(0, 4)) = 2
        _Reflectivity ("Reflectivity", Range(5, 15)) = 10
        _Diffuse ("Diffuse", Range(0, 1)) = 0.5
        _Ambient ("Ambient", Range(1, 0)) = 0.5
        _BumpMap ("Normal map", 2D) = "bump" {}
        _BumpOutline ("Bump Outline", Range(0, 1)) = 0
        _BumpFace ("Bump Face", Range(0, 1)) = 0
        _ReflectFaceColor ("Reflection Color", Color) = (0,0,0,1)
        _ReflectOutlineColor ("Reflection Color", Color) = (0,0,0,1)
        _Cube ("Reflection Cubemap", Cube) = "black" {}
        _EnvMatrixRotation ("Texture Rotation", Vector) = (0,0,0,0)
        _UnderlayColor ("Border Color", Color) = (0,0,0,0.5)
        _UnderlayOffsetX ("Border OffsetX", Range(-1, 1)) = 0
        _UnderlayOffsetY ("Border OffsetY", Range(-1, 1)) = 0
        _UnderlayDilate ("Border Dilate", Range(-1, 1)) = 0
        _UnderlaySoftness ("Border Softness", Range(0, 1)) = 0
        _GlowColor ("Color", Color) = (0,1,0,0.5)
        _GlowOffset ("Offset", Range(-1, 1)) = 0
        _GlowInner ("Inner", Range(0, 1)) = 0.05
        _GlowOuter ("Outer", Range(0, 1)) = 0.05
        _GlowPower ("Falloff", Range(1, 0)) = 0.75
        _WeightNormal ("Weight Normal", Float) = 0
        _WeightBold ("Weight Bold", Float) = 0.25
        _ShaderFlags ("Flags", Float) = 0
        _ScaleRatioA ("Scale RatioA", Float) = 1
        _ScaleRatioB ("Scale RatioB", Float) = 1
        _ScaleRatioC ("Scale RatioC", Float) = 1
        _MainTex ("Font Atlas", 2D) = "white" {}
        _FontTex1 ("Font Tex 1", 2D) = "black" {}
        _FontTex2 ("Font Tex 2", 2D) = "black" {}
        _FontTex3 ("Font Tex 3", 2D) = "black" {}
        _FontTex4 ("Font Tex 4", 2D) = "black" {}
        _FontTex5 ("Font Tex 5", 2D) = "black" {}
        _FontTex6 ("Font Tex 6", 2D) = "black" {}
        _FontTex7 ("Font Tex 7", 2D) = "black" {}
        _FontTex8 ("Font Tex 8", 2D) = "black" {}
        _TextureWidth ("Texture Width", Float) = 1024
        _TextureHeight ("Texture Height", Float) = 1024
        _GradientScale ("Gradient Scale", Float) = 5
        _ScaleX ("Scale X", Float) = 1
        _ScaleY ("Scale Y", Float) = 1
        _PerspectiveFilter ("Perspective Correction", Range(0, 1)) = 0.875
        _Sharpness ("Sharpness", Range(-1, 1)) = 0
        _VertexOffsetX ("Vertex OffsetX", Float) = 0
        _VertexOffsetY ("Vertex OffsetY", Float) = 0
        _MaskCoord ("Mask Coordinates", Vector) = (0,0,32767,32767)
        _ClipRect ("Clip Rect", Vector) = (-32767,-32767,32767,32767)
        _MaskSoftnessX ("Mask SoftnessX", Float) = 0
        _MaskSoftnessY ("Mask SoftnessY", Float) = 0
        _StencilComp ("Stencil Comparison", Float) = 8
        _Stencil ("Stencil ID", Float) = 0
        _StencilOp ("Stencil Operation", Float) = 0
        _StencilWriteMask ("Stencil Write Mask", Float) = 255
        _StencilReadMask ("Stencil Read Mask", Float) = 255
        _CullMode ("Cull Mode", Float) = 0
        _ColorMask ("Color Mask", Float) = 15
    }

    SubShader
    {
        Tags { "IgnoreProjector"="True" "Queue"="Transparent" "RenderType"="Transparent" }
        Stencil
        {
            Ref [_Stencil]
            Comp [_StencilComp]
            Pass [_StencilOp]
            ReadMask [_StencilReadMask]
            WriteMask [_StencilWriteMask]
        }
        Cull Off
        Lighting Off
        ZWrite Off
        ZTest Always
        Blend One OneMinusSrcAlpha
        ColorMask [_ColorMask]

        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"

            UNITY_DECLARE_TEX2DARRAY(_SpriteTex);
            sampler2D _FaceTex;
            float4 _FaceTex_ST;
            float _FaceUVSpeedX;
            float _FaceUVSpeedY;
            fixed4 _FaceColor;
            float _FaceDilate;

            sampler2D _OutlineTex;
            float4 _OutlineTex_ST;
            float _OutlineUVSpeedX;
            float _OutlineUVSpeedY;
            fixed4 _OutlineColor;
            float _OutlineWidth;
            float _OutlineSoftness;

            sampler2D _MainTex;
            sampler2D _FontTex1;
            sampler2D _FontTex2;
            sampler2D _FontTex3;
            sampler2D _FontTex4;
            sampler2D _FontTex5;
            sampler2D _FontTex6;
            sampler2D _FontTex7;
            sampler2D _FontTex8;

            float _WeightNormal;
            float _WeightBold;
            float _ScaleRatioA;
            float _ScaleRatioB;
            float _ScaleRatioC;
            float _TextureWidth;
            float _TextureHeight;
            float _GradientScale;
            float _Sharpness;
            float _VertexOffsetX;
            float _VertexOffsetY;
            float4 _ClipRect;

            // Arrays populated by HUDUber.MeshUIFontHelper._refreshFontCconfigDatas()
            float4 outline_color[50];
            float outline_thickness[50];
            float outline_dilate[50];
            float4 underlay_color[50];
            float underlay_offsetx[50];
            float underlay_offsety[50];
            float underlay_dilate[50];
            float underlay_softness[50];

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                fixed4 color : COLOR;
                float4 texcoord0 : TEXCOORD0;
                float2 texcoord1 : TEXCOORD1;
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                fixed4 color : COLOR0;
                float4 uv : TEXCOORD0;       // xy = uv, z = atlas/font idx, w = <0 sprite / >=0 sdf cfg idx
                float4 texUv : TEXCOORD1;    // xy = faceTex uv, zw = outlineTex uv
                float2 styleMeta : TEXCOORD2; // x = weight bias, y = 1 if bold
                float2 localPos : TEXCOORD3;
            };

            float SampleFontAlpha(int fontIdx, float2 uv)
            {
                float a = 0.0;
                if (fontIdx == 0) a = tex2D(_FontTex1, uv).a;
                else if (fontIdx == 1) a = tex2D(_FontTex2, uv).a;
                else if (fontIdx == 2) a = tex2D(_FontTex3, uv).a;
                else if (fontIdx == 3) a = tex2D(_FontTex4, uv).a;
                else if (fontIdx == 4) a = tex2D(_FontTex5, uv).a;
                else if (fontIdx == 5) a = tex2D(_FontTex6, uv).a;
                else if (fontIdx == 6) a = tex2D(_FontTex7, uv).a;
                else if (fontIdx == 7) a = tex2D(_FontTex8, uv).a;
                else a = tex2D(_MainTex, uv).a;
                return a;
            }

            v2f vert(appdata v)
            {
                v2f o;
                float4 vertPos = v.vertex;
                vertPos.xy += float2(_VertexOffsetX, _VertexOffsetY);
                o.pos = UnityObjectToClipPos(vertPos);
                o.color = v.color;
                o.uv = v.texcoord0;
                o.localPos = vertPos.xy;

                float isBold = (v.texcoord1.y <= 0.0) ? 1.0 : 0.0;
                o.styleMeta = float2(lerp(_WeightNormal, _WeightBold, isBold) * 0.25, isBold);

                // Unpack auxiliary UV from texcoord1.x as in official DXBC
                float uz = floor(v.texcoord1.x * 0.000244140625);
                float uw = v.texcoord1.x - uz * 4096.0;
                float2 auxUv = float2(uw, uz) * 0.001953125;
                o.texUv.xy = auxUv * _FaceTex_ST.xy + _FaceTex_ST.zw;
                o.texUv.zw = auxUv * _OutlineTex_ST.xy + _OutlineTex_ST.zw;
                return o;
            }

            fixed4 frag(v2f i) : SV_Target
            {
                // Sprite path: TEXCOORD0.w < 0 -> sample Texture2DArray slice TEXCOORD0.z
                if (i.uv.w < 0.0)
                {
                    float4 sp = UNITY_SAMPLE_TEX2DARRAY_LOD(_SpriteTex, float3(i.uv.xy, max(round(i.uv.z), 0.0)), 0.0);
                    float4 outCol = sp * i.color;
                    outCol.rgb *= outCol.a;
                    return outCol;
                }

                // SDF text path
                int fontIdx = (int)round(i.uv.z);
                int cfgIdx = clamp((int)round(i.uv.w), 0, 49);

                float d = SampleFontAlpha(fontIdx, i.uv.xy);
                float fw = max(fwidth(d) * (1.0 - saturate(_Sharpness) * 0.5), 1e-4);

                float scaleA = max(_ScaleRatioA, 0.001);
                float outThick = (outline_thickness[cfgIdx] > 0.0 || outline_color[cfgIdx].a > 0.0)
                    ? outline_thickness[cfgIdx]
                    : _OutlineWidth;
                float outDil = outline_dilate[cfgIdx] + _FaceDilate;
                float bias = 0.5 - (i.styleMeta.x + outDil * 0.25) * scaleA;
                float halfOut = outThick * 0.25 * scaleA;

                float soft = max(_OutlineSoftness * 0.25 * scaleA, fw * 0.5);
                float faceAlpha = smoothstep(bias - fw * 0.5, bias + fw * 0.5, d);

                float4 faceColor = i.color * _FaceColor;
                float4 fcTex = tex2D(_FaceTex, i.texUv.xy + float2(_FaceUVSpeedX, _FaceUVSpeedY) * _Time.y);
                faceColor.rgb *= fcTex.rgb;
                faceColor.a *= fcTex.a;

                float4 oCol = (outline_color[cfgIdx].a > 0.001) ? outline_color[cfgIdx] : _OutlineColor;
                float4 otTex = tex2D(_OutlineTex, i.texUv.zw + float2(_OutlineUVSpeedX, _OutlineUVSpeedY) * _Time.y);
                oCol *= otTex;

                float outAlpha = 0.0;
                if (halfOut > 1e-4 && oCol.a > 0.001)
                {
                    outAlpha = smoothstep(bias - halfOut - soft, bias - halfOut + soft, d);
                }

                // Compose premultiplied outline beneath face
                float4 res = float4(oCol.rgb * oCol.a, oCol.a) * outAlpha;
                float4 facePma = float4(faceColor.rgb * faceColor.a, faceColor.a) * faceAlpha;
                res = facePma + res * (1.0 - facePma.a);

                // Optional underlay shadow
                float4 uCol = underlay_color[cfgIdx];
                if (uCol.a > 0.001)
                {
                    float2 texSz = float2(max(_TextureWidth, 1.0), max(_TextureHeight, 1.0));
                    float gScale = max(_GradientScale, 1.0);
                    float2 uOff = float2(underlay_offsetx[cfgIdx], underlay_offsety[cfgIdx]) * (gScale / texSz);
                    float ud = SampleFontAlpha(fontIdx, i.uv.xy - uOff);
                    float uSoft = max(underlay_softness[cfgIdx] * 0.5, fw);
                    float uBias = 0.5 - (i.styleMeta.x + underlay_dilate[cfgIdx] * 0.25) * scaleA;
                    float uAlpha = smoothstep(uBias - uSoft, uBias + uSoft, ud) * uCol.a;
                    float4 uPma = float4(uCol.rgb * uAlpha, uAlpha);
                    res = res + uPma * (1.0 - res.a);
                }

                return res;
            }
            ENDCG
        }
    }
    FallBack Off
}
