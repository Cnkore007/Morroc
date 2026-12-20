// Mac Metal reconstruction of PostFX/Universal Render Pipeline/BokehDepthOfField (b27aef35c2b67c45.bundle).
Shader "PostFX/Universal Render Pipeline/BokehDepthOfField"
{
    Properties
    {
    }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" }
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
        Pass { Name "Bokeh Depth Of Field CoC" Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_copy
            ENDCG
        }
        Pass { Name "Bokeh Depth Of Field Prefilter" Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_copy
            ENDCG
        }
        Pass { Name "Bokeh Depth Of Field Blur" Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_copy
            ENDCG
        }
        Pass { Name "Bokeh Depth Of Field Post Blur" Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_copy
            ENDCG
        }
        Pass { Name "Bokeh Depth Of Field Composite" Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_copy
            ENDCG
        }
        Pass { Name "Bokeh Depth Of Field test" Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_copy
            ENDCG
        }
        Pass { Name "IrisBlur Depth Of Field CoC" Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_copy
            ENDCG
        }
        Pass { Name "IrisBlur Depth Of Field Blur test" Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_copy
            ENDCG
        }
        Pass { Name "IrisBlur Depth Of Field Prefilter" Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_copy
            ENDCG
        }
        Pass { Name "IrisBlur Depth Of Field Blur" Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert_fs
            #pragma fragment frag_copy
            ENDCG
        }
    }
    FallBack Off
}
