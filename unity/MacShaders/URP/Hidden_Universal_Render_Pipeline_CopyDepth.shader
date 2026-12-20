// Mac Metal reconstruction of Hidden/Universal Render Pipeline/CopyDepth (b27aef35c2b67c45.bundle).
Shader "Hidden/Universal Render Pipeline/CopyDepth"
{
    Properties
    {
    }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" }
        CGINCLUDE
        #pragma target 3.5
        #include "UnityCG.cginc"
        sampler2D _BlitTexture; float4 _BlitTexture_TexelSize;
        sampler2D _BlitTex; float4 _BlitTex_TexelSize;
        sampler2D _MainTex; float4 _MainTex_TexelSize;
        sampler2D _SourceTex;
        float4 _BlitScaleBias;
        struct v2f { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; };
        v2f vert_fs(uint vertexID : SV_VertexID)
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
        float4 SampleInput(float2 uv)
        {
            if (_BlitTexture_TexelSize.z >= 16.0) return tex2D(_BlitTexture, uv);
            if (_BlitTex_TexelSize.z >= 16.0) return tex2D(_BlitTex, uv);
            if (_MainTex_TexelSize.z >= 16.0) return tex2D(_MainTex, uv);
            return float4(0.0, 0.0, 0.0, 1.0);
        }
        float4 frag_copy(v2f i) : SV_Target { return SampleInput(i.uv); }
        float4 frag_stopnan(v2f i) : SV_Target
        {
            float4 c = SampleInput(i.uv);
            return float4(any(isnan(c.rgb) || isinf(c.rgb)) ? float3(0, 0, 0) : c.rgb, c.a);
        }
        float4 frag_lut(v2f i) : SV_Target
        {
            float stripW = 32.0;
            float u = i.uv.x * stripW;
            float b = floor(u) / (stripW - 1.0);
            float r = frac(u);
            return float4(saturate(float3(r, i.uv.y, b)), 1.0);
        }
        ENDCG
        CGINCLUDE
        sampler2D _CameraDepthAttachment;
        float4 frag_depth_color(v2f i) : SV_Target
        {
            float d = tex2D(_CameraDepthAttachment, i.uv).r;
            return float4(d, d, d, 1.0);
        }
        float4 frag_depth_out(v2f i, out float outDepth : SV_Depth) : SV_Target
        {
            float d = tex2D(_CameraDepthAttachment, i.uv).r;
            outDepth = d;
            return float4(d, d, d, 1.0);
        }
        ENDCG
        Pass { Name "CopyDepth" Cull Off ZWrite On ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_sel
            #pragma multi_compile _ _OUTPUT_DEPTH
            #ifdef _OUTPUT_DEPTH
            float4 frag_sel(v2f i, out float outDepth : SV_Depth) : SV_Target { return frag_depth_out(i, outDepth); }
            #else
            float4 frag_sel(v2f i) : SV_Target { return frag_depth_color(i); }
            #endif
            ENDCG
        }
    }
    FallBack Off
}
