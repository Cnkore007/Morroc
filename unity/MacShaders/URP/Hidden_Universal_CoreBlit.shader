// Metal fullscreen-triangle replacement for Hidden/Universal/CoreBlit (25 passes).
Shader "Hidden/Universal/CoreBlit"
{
    Properties
    {
        _BlitTexture ("Blit Texture", 2D) = "black" {}
    }

    CGINCLUDE
    #include "UnityCG.cginc"

    sampler2D _BlitTexture;
    float4 _BlitScaleBias;
    float4 _BlitScaleBiasRt;
    float _BlitMipLevel;

    struct v2f
    {
        float4 pos : SV_POSITION;
        float2 uv : TEXCOORD0;
    };

    v2f vert_core(uint vertexID : SV_VertexID)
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

    float4 frag_core(v2f i) : SV_Target
    {
        return tex2Dlod(_BlitTexture, float4(i.uv, 0.0, _BlitMipLevel));
    }
    ENDCG

    SubShader
    {
        Tags { "RenderType"="Opaque" "RenderPipeline"="UniversalPipeline" }
        LOD 100
        ZTest Always ZWrite Off Cull Off

        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
        Pass
        {
            CGPROGRAM
            #pragma target 3.5
            #pragma vertex vert_core
            #pragma fragment frag_core
            ENDCG
        }
    }
    FallBack Off
}
