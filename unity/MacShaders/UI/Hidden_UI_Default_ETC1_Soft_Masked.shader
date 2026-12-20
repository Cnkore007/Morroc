// Mac Metal reconstruction of Hidden/UI Default ETC1 (Soft Masked).
Shader "Hidden/UI Default ETC1 (Soft Masked)"
{
    Properties
    {
        [PerRendererData] _MainTex ("Sprite Texture", 2D) = "white" {}
        _AlphaTex ("Alpha Texture", 2D) = "white" {}
        _Color ("Tint", Color) = (1,1,1,1)
        _SoftMask ("SoftMask", 2D) = "white" {}
        _StencilComp ("Stencil Comparison", Float) = 8
        _Stencil ("Stencil ID", Float) = 0
        _StencilOp ("Stencil Operation", Float) = 0
        _StencilWriteMask ("Stencil Write Mask", Float) = 255
        _StencilReadMask ("Stencil Read Mask", Float) = 255
        _ColorMask ("Color Mask", Float) = 15
        [Toggle(UNITY_UI_ALPHACLIP)] _UseUIAlphaClip ("Use Alpha Clip", Float) = 0
    }
    SubShader
    {
        Tags { "CanUseSpriteAtlas"="True" "IgnoreProjector"="True" "PreviewType"="Plane" "Queue"="Transparent" "RenderType"="Transparent" }
        Stencil { Ref [_Stencil] Comp [_StencilComp] Pass [_StencilOp] ReadMask [_StencilReadMask] WriteMask [_StencilWriteMask] }
        Cull Off Lighting Off ZWrite Off ZTest [unity_GUIZTestMode]
        Blend SrcAlpha OneMinusSrcAlpha
        ColorMask [_ColorMask]
        Pass
        {
            Name "Default"
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_local _ UNITY_UI_CLIP_RECT
            #pragma multi_compile_local _ UNITY_UI_ALPHACLIP
            #include "UnityCG.cginc"
            sampler2D _MainTex; sampler2D _AlphaTex; float4 _AlphaTex_TexelSize;
            sampler2D _SoftMask; float4 _SoftMask_TexelSize;
            fixed4 _Color; fixed4 _TextureSampleAdd; float4 _ClipRect;
            float4x4 _GameObjectToMask; float4 _SoftMaskRect;
            struct appdata { float4 vertex : POSITION; float4 color : COLOR; float2 uv : TEXCOORD0; };
            struct v2f { float4 pos : SV_POSITION; fixed4 color : COLOR; float2 uv : TEXCOORD0; float4 wpos : TEXCOORD1; };
            v2f vert(appdata v)
            {
                v2f o; o.wpos = v.vertex; o.pos = UnityObjectToClipPos(v.vertex); o.uv = v.uv; o.color = v.color * _Color; return o;
            }
            fixed4 frag(v2f i) : SV_Target
            {
                half4 c = tex2D(_MainTex, i.uv) + _TextureSampleAdd;
                if (_AlphaTex_TexelSize.z >= 16.0) c.a = tex2D(_AlphaTex, i.uv).r;
                c *= i.color;
                #ifdef UNITY_UI_CLIP_RECT
                float2 ins = step(_ClipRect.xy, i.wpos.xy) * step(i.wpos.xy, _ClipRect.zw);
                c.a *= ins.x * ins.y;
                #endif
                if (_SoftMask_TexelSize.z >= 16.0)
                {
                    float4 mp = mul(_GameObjectToMask, i.wpos);
                    float2 span = max(_SoftMaskRect.zw - _SoftMaskRect.xy, float2(1e-4, 1e-4));
                    float2 muv = (mp.xy - _SoftMaskRect.xy) / span;
                    float inside = step(0.0, muv.x) * step(muv.x, 1.0) * step(0.0, muv.y) * step(muv.y, 1.0);
                    c.a *= tex2D(_SoftMask, saturate(muv)).a * inside;
                }
                #ifdef UNITY_UI_ALPHACLIP
                clip(c.a - 0.001);
                #endif
                return c;
            }
            ENDCG
        }
    }
    FallBack Off
}
