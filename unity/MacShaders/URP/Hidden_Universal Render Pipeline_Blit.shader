// Metal fullscreen-triangle replacement for Hidden/Universal Render Pipeline/Blit.
// Matches official SV_VertexID + _BlitScaleBias + _BlitTexture contract.
Shader "Hidden/Universal Render Pipeline/Blit"
{
    Properties
    {
        _BlitTexture ("Blit Texture", 2D) = "black" {}
    }
    SubShader
    {
        Tags { "RenderType"="Opaque" "RenderPipeline"="UniversalPipeline" }
        LOD 100
        ZTest Always ZWrite Off Cull Off

        Pass
        {
            Name "Blit"
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"

            sampler2D _BlitTexture;
            float4 _BlitScaleBias;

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
                return tex2D(_BlitTexture, i.uv);
            }
            ENDCG
        }
    }
    FallBack Off
}
