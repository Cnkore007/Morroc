// Mac Metal reconstruction of Hidden/Universal Render Pipeline/Bloom (b27aef35c2b67c45.bundle).
Shader "Hidden/Universal Render Pipeline/Bloom"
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
        float4 _Params;
        float4 frag_prefilter(v2f i) : SV_Target
        {
            float3 c = SampleInput(i.uv).rgb;
            float br = max(c.r, max(c.g, c.b));
            float th = max(_Params.x, 1.0);
            float w = max(0.0, br - th) / max(br, 1e-4);
            return float4(c * w, 1.0);
        }
        float4 frag_blur_h(v2f i) : SV_Target
        {
            float dx = (_BlitTexture_TexelSize.z >= 16.0 ? _BlitTexture_TexelSize.x : _MainTex_TexelSize.x);
            float3 s = SampleInput(i.uv).rgb * 0.4;
            s += (SampleInput(i.uv + float2(dx, 0)).rgb + SampleInput(i.uv - float2(dx, 0)).rgb) * 0.25;
            s += (SampleInput(i.uv + float2(2*dx, 0)).rgb + SampleInput(i.uv - float2(2*dx, 0)).rgb) * 0.05;
            return float4(s, 1.0);
        }
        float4 frag_blur_v(v2f i) : SV_Target
        {
            float dy = (_BlitTexture_TexelSize.z >= 16.0 ? _BlitTexture_TexelSize.y : _MainTex_TexelSize.y);
            float3 s = SampleInput(i.uv).rgb * 0.4;
            s += (SampleInput(i.uv + float2(0, dy)).rgb + SampleInput(i.uv - float2(0, dy)).rgb) * 0.25;
            s += (SampleInput(i.uv + float2(0, 2*dy)).rgb + SampleInput(i.uv - float2(0, 2*dy)).rgb) * 0.05;
            return float4(s, 1.0);
        }
        float4 frag_upsample(v2f i) : SV_Target
        {
            return float4(SampleInput(i.uv).rgb + tex2D(_SourceTex, i.uv).rgb, 1.0);
        }
        ENDCG
        Pass { Name "Bloom Prefilter" Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_prefilter
            ENDCG
        }
        Pass { Name "Bloom Blur Horizontal" Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_blur_h
            ENDCG
        }
        Pass { Name "Bloom Blur Vertical" Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_blur_v
            ENDCG
        }
        Pass { Name "Bloom Upsample" Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_upsample
            ENDCG
        }
    }
    FallBack Off
}
