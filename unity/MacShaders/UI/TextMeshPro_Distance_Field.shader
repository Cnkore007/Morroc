// Mac Metal reconstruction of TextMeshPro/Distance Field (b27aef35c2b67c45.bundle).
// Replaces AssetRipper's DummyShaderTextExporter (which compiles with isSupported=true
// yet outputs raw Alpha8 atlas bytes with Opaque blend and drops all text).
Shader "TextMeshPro/Distance Field"
{
    Properties
    {
        _FaceTex ("Face Texture", 2D) = "white" {}
        _FaceUVSpeedX ("Face UV Speed X", Range(-5, 5)) = 0
        _FaceUVSpeedY ("Face UV Speed Y", Range(-5, 5)) = 0
        [HDR] _FaceColor ("Face Color", Color) = (1,1,1,1)
        [HDR] _DownColor ("Down Color", Color) = (1,1,1,1)
        _FaceDilate ("Face Dilate", Range(-1, 1)) = 0
        [HDR] _OutlineColor ("Outline Color", Color) = (0,0,0,1)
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
        _LightAngle ("Light Angle", Range(0, 6.2831855)) = 3.1416
        [HDR] _SpecularColor ("Specular", Color) = (1,1,1,1)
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
        [HDR] _UnderlayColor ("Border Color", Color) = (0,0,0,0.5)
        _UnderlayOffsetX ("Border OffsetX", Range(-1, 1)) = 0
        _UnderlayOffsetY ("Border OffsetY", Range(-1, 1)) = 0
        _UnderlayDilate ("Border Dilate", Range(-1, 1)) = 0
        _UnderlaySoftness ("Border Softness", Range(0, 1)) = 0
        [HDR] _GlowColor ("Color", Color) = (0,1,0,0.5)
        _GlowOffset ("Offset", Range(-1, 1)) = 0
        _GlowInner ("Inner", Range(0, 1)) = 0.05
        _GlowOuter ("Outer", Range(0, 5)) = 0.05
        _GlowPower ("Falloff", Range(1, 0)) = 0.75
        _ArtEffectTex ("Art Effect Tex", 2D) = "black" {}
        _WeightNormal ("Weight Normal", Float) = 0
        _WeightBold ("Weight Bold", Float) = 0.5
        _ShaderFlags ("Flags", Float) = 0
        _ScaleRatioA ("Scale RatioA", Float) = 1
        _ScaleRatioB ("Scale RatioB", Float) = 1
        _ScaleRatioC ("Scale RatioC", Float) = 1
        _MainTex ("Font Atlas", 2D) = "white" {}
        _TextureWidth ("Texture Width", Float) = 512
        _TextureHeight ("Texture Height", Float) = 512
        _GradientScale ("Gradient Scale", Float) = 5
        _ScaleX ("Scale X", Float) = 1
        _ScaleY ("Scale Y", Float) = 1
        _PerspectiveFilter ("Perspective Correction", Range(0, 1)) = 0.875
        _Sharpness ("Sharpness", Range(-1, 1)) = 0
        _AtlasClip ("Atlas Clipping", Float) = 0.01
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
        Tags { "Queue"="Transparent" "IgnoreProjector"="True" "RenderType"="Transparent" }
        Stencil { Ref [_Stencil] Comp [_StencilComp] Pass [_StencilOp] ReadMask [_StencilReadMask] WriteMask [_StencilWriteMask] }
        Cull [_CullMode]
        ZWrite Off
        Lighting Off
        ZTest [unity_GUIZTestMode]
        Blend One OneMinusSrcAlpha
        ColorMask [_ColorMask]
        Pass
        {
            CGPROGRAM
            #pragma target 3.0
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_local _ OUTLINE_ON
            #pragma multi_compile_local _ UNITY_UI_CLIP_RECT
            #pragma multi_compile_local _ UNITY_UI_ALPHACLIP
            #include "UnityCG.cginc"

            sampler2D _MainTex;
            fixed4 _FaceColor;
            fixed4 _OutlineColor;
            float _FaceDilate;
            float _OutlineWidth;
            float _OutlineSoftness;
            float _WeightNormal;
            float _WeightBold;
            float _ScaleRatioA;
            float _GradientScale;
            float _VertexOffsetX;
            float _VertexOffsetY;
            float4 _ClipRect;
            float _MaskSoftnessX;
            float _MaskSoftnessY;

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                fixed4 color : COLOR;
                float2 uv : TEXCOORD0;
                float2 uv2 : TEXCOORD1;
            };
            struct v2f
            {
                float4 pos : SV_POSITION;
                fixed4 faceCol : COLOR;
                fixed4 outCol : COLOR1;
                float2 uv : TEXCOORD0;
                float4 mask : TEXCOORD1;
                float4 param : TEXCOORD2;
            };

            v2f vert(appdata v)
            {
                v2f o;
                float bold = step(v.uv2.y, -0.0001);
                float4 vertPos = v.vertex;
                vertPos.x += _VertexOffsetX;
                vertPos.y += _VertexOffsetY;
                o.pos = UnityObjectToClipPos(vertPos);
                o.uv = v.uv;
                o.faceCol = v.color * _FaceColor;
                o.faceCol.rgb *= o.faceCol.a;
                o.outCol = _OutlineColor;
                o.outCol.a *= v.color.a;
                o.outCol.rgb *= o.outCol.a;
                float ratioA = (_ScaleRatioA > 0.001) ? _ScaleRatioA : 1.0;
                float weight = lerp(_WeightNormal, _WeightBold, bold) / 4.0;
                weight = (weight + _FaceDilate) * ratioA * 0.5;
                float bias = 0.5 - weight;
                float outline = _OutlineWidth * ratioA * 0.5;
                float soft = _OutlineSoftness * ratioA * 0.5;
                o.param = float4(bias, outline, max(soft, 0.04), max(_GradientScale, 1.0));
                o.mask = float4(vertPos.xy, 0, 0);
                return o;
            }
            fixed4 frag(v2f i) : SV_Target
            {
                float d = tex2D(_MainTex, i.uv).a;
                float aa = max(fwidth(d), 0.02);
                float bias = i.param.x;
                float outline = i.param.y;
                float soft = max(i.param.z, aa);
                float faceMask = smoothstep(bias - aa, bias + aa, d);
                float4 col = i.faceCol * faceMask;
                #ifdef OUTLINE_ON
                float outEdge = bias - outline;
                float outMask = smoothstep(outEdge - soft, outEdge + soft, d);
                col = lerp(i.outCol * outMask, i.faceCol, faceMask);
                #endif
                #ifdef UNITY_UI_CLIP_RECT
                float2 m = clamp((_ClipRect.zw - _ClipRect.xy - abs(i.mask.xy * 2.0 - (_ClipRect.xy + _ClipRect.zw))) / max(float2(_MaskSoftnessX, _MaskSoftnessY), float2(1e-3, 1e-3)), 0.0, 1.0);
                col *= m.x * m.y;
                #endif
                #ifdef UNITY_UI_ALPHACLIP
                clip(col.a - 0.001);
                #endif
                return col;
            }
            ENDCG
        }
    }
    FallBack Off
}
