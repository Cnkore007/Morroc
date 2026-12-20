// Mac Metal reconstruction of PostFX/Fxaa (b27aef35c2b67c45.bundle).
Shader "PostFX/Fxaa"
{
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" }
        Pass
        {
            Name "FXAA"
            Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            sampler2D _MainTex; float4 _MainTex_TexelSize;
            struct v2f { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; };
            v2f vert(appdata_img v) { v2f o; o.pos = UnityObjectToClipPos(v.vertex); o.uv = v.texcoord; return o; }
            float Luma(float3 c) { return dot(c, float3(0.299, 0.587, 0.114)); }
            fixed4 frag(v2f i) : SV_Target
            {
                float2 px = _MainTex_TexelSize.xy;
                float4 c = tex2D(_MainTex, i.uv);
                float lM = Luma(c.rgb);
                float lN = Luma(tex2D(_MainTex, i.uv + float2(0, px.y)).rgb);
                float lS = Luma(tex2D(_MainTex, i.uv - float2(0, px.y)).rgb);
                float lE = Luma(tex2D(_MainTex, i.uv + float2(px.x, 0)).rgb);
                float lW = Luma(tex2D(_MainTex, i.uv - float2(px.x, 0)).rgb);
                float rng = max(max(lN, lS), max(max(lE, lW), lM)) - min(min(lN, lS), min(min(lE, lW), lM));
                if (rng < 0.0625) return c;
                float2 dir = float2(-((lN + lS) - 2.0 * lM), ((lE + lW) - 2.0 * lM));
                float dmax = max(abs(dir.x), abs(dir.y));
                dir = (dmax > 1e-4) ? clamp(dir / dmax, -1.0, 1.0) * px * 0.5 : float2(0, 0);
                float3 avg = 0.5 * (tex2D(_MainTex, i.uv - dir).rgb + tex2D(_MainTex, i.uv + dir).rgb);
                return float4(lerp(c.rgb, avg, 0.5), c.a);
            }
            ENDCG
        }
    }
    FallBack Off
}
