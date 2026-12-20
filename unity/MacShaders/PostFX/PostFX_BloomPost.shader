// Mac Metal reconstruction of PostFX/BloomPost (all 12 pass names from b27aef35c2b67c45.bundle).
Shader "PostFX/BloomPost"
{
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" }
        CGINCLUDE
        #include "UnityCG.cginc"
        sampler2D _MainTex; float4 _MainTex_TexelSize;
        sampler2D _SourceTex;
        float4 _Params;
        struct v2f { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; };
        v2f vert(appdata_img v) { v2f o; o.pos = UnityObjectToClipPos(v.vertex); o.uv = v.texcoord; return o; }
        fixed4 fragCopy(v2f i) : SV_Target { return tex2D(_MainTex, i.uv); }
        fixed4 fragPrefilter(v2f i) : SV_Target
        {
            float3 c = tex2D(_MainTex, i.uv).rgb;
            float br = max(c.r, max(c.g, c.b));
            float th = max(_Params.x, 1.0);
            float contrib = max(0.0, br - th) / max(br, 1e-4);
            return fixed4(c * contrib, 1.0);
        }
        fixed4 fragBlurH(v2f i) : SV_Target
        {
            float dx = _MainTex_TexelSize.x;
            float3 s = tex2D(_MainTex, i.uv).rgb * 0.4;
            s += (tex2D(_MainTex, i.uv + float2(dx, 0)).rgb + tex2D(_MainTex, i.uv - float2(dx, 0)).rgb) * 0.25;
            s += (tex2D(_MainTex, i.uv + float2(2*dx, 0)).rgb + tex2D(_MainTex, i.uv - float2(2*dx, 0)).rgb) * 0.05;
            return fixed4(s, 1.0);
        }
        fixed4 fragBlurV(v2f i) : SV_Target
        {
            float dy = _MainTex_TexelSize.y;
            float3 s = tex2D(_MainTex, i.uv).rgb * 0.4;
            s += (tex2D(_MainTex, i.uv + float2(0, dy)).rgb + tex2D(_MainTex, i.uv - float2(0, dy)).rgb) * 0.25;
            s += (tex2D(_MainTex, i.uv + float2(0, 2*dy)).rgb + tex2D(_MainTex, i.uv - float2(0, 2*dy)).rgb) * 0.05;
            return fixed4(s, 1.0);
        }
        fixed4 fragUpsample(v2f i) : SV_Target
        {
            return fixed4(tex2D(_MainTex, i.uv).rgb + tex2D(_SourceTex, i.uv).rgb, 1.0);
        }
        fixed4 fragMerge(v2f i) : SV_Target
        {
            return fixed4(tex2D(_MainTex, i.uv).rgb + tex2D(_SourceTex, i.uv).rgb * saturate(_Params.y), 1.0);
        }
        ENDCG
        Pass { Name "Bloom Prefilter" Cull Off ZWrite Off ZTest Always CGPROGRAM
#pragma vertex vert
#pragma fragment fragPrefilter
ENDCG }
        Pass { Name "Bloom Blur Horizontal" Cull Off ZWrite Off ZTest Always CGPROGRAM
#pragma vertex vert
#pragma fragment fragBlurH
ENDCG }
        Pass { Name "Bloom Blur Vertical" Cull Off ZWrite Off ZTest Always CGPROGRAM
#pragma vertex vert
#pragma fragment fragBlurV
ENDCG }
        Pass { Name "Bloom Upsample" Cull Off ZWrite Off ZTest Always CGPROGRAM
#pragma vertex vert
#pragma fragment fragUpsample
ENDCG }
        Pass { Name "Copy" Cull Off ZWrite Off ZTest Always CGPROGRAM
#pragma vertex vert
#pragma fragment fragCopy
ENDCG }
        Pass { Name "Set Up" Cull Off ZWrite Off ZTest Always CGPROGRAM
#pragma vertex vert
#pragma fragment fragCopy
ENDCG }
        Pass { Name "Down Sample" Cull Off ZWrite Off ZTest Always CGPROGRAM
#pragma vertex vert
#pragma fragment fragCopy
ENDCG }
        Pass { Name "Up Sample" Cull Off ZWrite Off ZTest Always CGPROGRAM
#pragma vertex vert
#pragma fragment fragUpsample
ENDCG }
        Pass { Name "Sun Merge" Cull Off ZWrite Off ZTest Always CGPROGRAM
#pragma vertex vert
#pragma fragment fragMerge
ENDCG }
        Pass { Name "New Gaussian H" Cull Off ZWrite Off ZTest Always CGPROGRAM
#pragma vertex vert
#pragma fragment fragBlurH
ENDCG }
        Pass { Name "New Gaussian V" Cull Off ZWrite Off ZTest Always CGPROGRAM
#pragma vertex vert
#pragma fragment fragBlurV
ENDCG }
        Pass { Name "UIBloom Merge" Cull Off ZWrite Off ZTest Always CGPROGRAM
#pragma vertex vert
#pragma fragment fragMerge
ENDCG }
    }
    FallBack Off
}
