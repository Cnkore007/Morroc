// Mac Metal reconstruction of Spine/SkeletonGraphic (b27aef35c2b67c45.bundle).
Shader "Spine/SkeletonGraphic"
{
    Properties
    {
        [PerRendererData] _MainTex ("Sprite Texture", 2D) = "white" {}
        [Toggle(_STRAIGHT_ALPHA_INPUT)] _StraightAlphaInput ("Straight Alpha Texture", Int) = 0
        [Toggle(_CANVAS_GROUP_COMPATIBLE)] _CanvasGroupCompatible ("CanvasGroup Compatible", Int) = 1
        _Color ("Tint", Color) = (1,1,1,1)
        _StencilComp ("Stencil Comparison", Float) = 8
        _Stencil ("Stencil ID", Float) = 0
        _StencilOp ("Stencil Operation", Float) = 0
        _StencilWriteMask ("Stencil Write Mask", Float) = 255
        _StencilReadMask ("Stencil Read Mask", Float) = 255
        _ColorMask ("Color Mask", Float) = 15
        [Toggle(UNITY_UI_ALPHACLIP)] _UseUIAlphaClip ("Use Alpha Clip", Float) = 0
        _OutlineWidth ("Outline Width", Range(0, 8)) = 3
        [Toggle(_USE_SCREENSPACE_OUTLINE_WIDTH)] _UseScreenSpaceOutlineWidth ("Width in Screen Space", Float) = 0
        _OutlineColor ("Outline Color", Color) = (1,1,0,1)
        _Fill ("Fill", Float) = 0
        _OutlineReferenceTexWidth ("Reference Texture Width", Int) = 1024
        _ThresholdEnd ("Outline Threshold", Range(0, 1)) = 0.25
        _OutlineSmoothness ("Outline Smoothness", Range(0, 1)) = 1
        [Toggle(_USE8NEIGHBOURHOOD_ON)] _Use8Neighbourhood ("Sample 8 Neighbours", Float) = 1
        _OutlineOpaqueAlpha ("Opaque Alpha", Range(0, 1)) = 1
        _OutlineMipLevel ("Outline Mip Level", Range(0, 3)) = 0
        _TintColor ("Tint Color", Color) = (1,1,1,1)
        _TintProgress ("Tint Progress", Range(0, 1)) = 0
        _TintDirection ("Tint Direction", Float) = 0
        _TintSoftness ("Tint Softness", Range(0, 1)) = 0.1
        _TintBounds ("Tint Bounds", Vector) = (0,0,1,1)
        _GradientDirection ("Gradient Direction", Float) = 0
        _GradientDepth ("Gradient Depth", Range(0, 1)) = 0
        _GradientMaskColor ("Gradient Mask Color", Color) = (1,1,1,1)
    }
    SubShader
    {
        Tags { "CanUseSpriteAtlas"="True" "IgnoreProjector"="True" "PreviewType"="Plane" "Queue"="Transparent" "RenderType"="Transparent" }
        Stencil { Ref [_Stencil] Comp [_StencilComp] Pass [_StencilOp] ReadMask [_StencilReadMask] WriteMask [_StencilWriteMask] }
        Cull Off Lighting Off ZWrite Off ZTest [unity_GUIZTestMode]
        Blend One OneMinusSrcAlpha
        ColorMask [_ColorMask]
        Pass
        {
            Name "Normal"
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_local _ UNITY_UI_CLIP_RECT
            #pragma multi_compile_local _ UNITY_UI_ALPHACLIP
            #pragma shader_feature_local _ _STRAIGHT_ALPHA_INPUT
            #pragma shader_feature_local _ _CANVAS_GROUP_COMPATIBLE
            #include "UnityCG.cginc"
            sampler2D _MainTex; float4 _MainTex_ST;
            fixed4 _Color; fixed4 _TextureSampleAdd; float4 _ClipRect;
            float _StraightAlphaInput; float _CanvasGroupCompatible;
            struct appdata { float4 vertex : POSITION; float4 color : COLOR; float2 uv : TEXCOORD0; };
            struct v2f { float4 pos : SV_POSITION; fixed4 color : COLOR; float2 uv : TEXCOORD0; float4 wpos : TEXCOORD1; };
            v2f vert(appdata v)
            {
                v2f o;
                o.wpos = v.vertex;
                o.pos = UnityObjectToClipPos(v.vertex);
                o.uv = TRANSFORM_TEX(v.uv, _MainTex);
                o.color = v.color * _Color;
                return o;
            }
            fixed4 frag(v2f i) : SV_Target
            {
                half4 tex = tex2D(_MainTex, i.uv) + _TextureSampleAdd;
                half4 col = tex * i.color;
                if (_StraightAlphaInput > 0.5)
                {
                    col.rgb *= col.a;
                }
                else if (_CanvasGroupCompatible > 0.5)
                {
                    col.rgb *= i.color.a;
                }
                #ifdef UNITY_UI_CLIP_RECT
                float2 ins = step(_ClipRect.xy, i.wpos.xy) * step(i.wpos.xy, _ClipRect.zw);
                col *= ins.x * ins.y;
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
