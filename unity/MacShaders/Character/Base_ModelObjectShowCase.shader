// Mac Metal reconstruction of Base/ModelObjectShowCase (b27aef35c2b67c45.bundle).
Shader "Base/ModelObjectShowCase"
{
    Properties
    {
        _MainTex ("Texture", 2D) = "white" {}
        _StencilValue ("Stencil Value", Float) = 0
    }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        Pass
        {
            Name "ForwardLit"
            Cull Back
            ZWrite Off
            ZTest LEqual
            Stencil { Ref [_StencilValue] Comp Always Pass Replace }

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex vert
            #pragma fragment frag

            Texture2D _MainTex;
            SamplerState sampler_MainTex;
            float4x4 unity_MatrixVP;

            cbuffer UnityPerDraw
            {
                float4x4 unity_ObjectToWorld;
                float4x4 unity_WorldToObject;
                float4 unity_LODFade;
                float4 unity_WorldTransformParams;
            };
            cbuffer UnityPerMaterial
            {
                float4 _MainTex_ST;
                float _StencilValue;
            };

            struct appdata { float4 vertex : POSITION; float3 normal : NORMAL; float2 uv : TEXCOORD0; };
            struct v2f { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; float3 normalWS : TEXCOORD1; };

            v2f vert(appdata v)
            {
                v2f o;
                o.pos = mul(unity_MatrixVP, mul(unity_ObjectToWorld, float4(v.vertex.xyz, 1.0)));
                o.uv = v.uv * _MainTex_ST.xy + _MainTex_ST.zw;
                o.normalWS = mul(v.normal, (float3x3)unity_WorldToObject);
                return o;
            }
            float4 frag(v2f i) : SV_Target
            {
                float4 col = _MainTex.Sample(sampler_MainTex, i.uv);
                float lenSq = dot(i.normalWS, i.normalWS);
                float3 n = lenSq > 1e-6 ? i.normalWS * rsqrt(lenSq) : float3(0, 1, 0);
                float ndl = dot(n, normalize(float3(0.4, 0.8, 0.45))) * 0.5 + 0.5;
                col.rgb *= (0.55 + 0.45 * ndl);
                return col;
            }
            ENDHLSL
        }
    }
    FallBack Off
}
