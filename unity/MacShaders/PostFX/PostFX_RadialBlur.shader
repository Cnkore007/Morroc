// Mac Metal reconstruction of PostFX/RadialBlur (b27aef35c2b67c45.bundle).
Shader "PostFX/RadialBlur"
{
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" }
        Pass
        {
            Name "Radial Blur"
            Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            sampler2D _MainTex; float4 _RadialBlurParams;
            struct v2f { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; };
            v2f vert(appdata_img v) { v2f o; o.pos = UnityObjectToClipPos(v.vertex); o.uv = v.texcoord; return o; }
            fixed4 frag(v2f i) : SV_Target
            {
                float radius = _RadialBlurParams.z;
                if (abs(radius) < 1e-4) return tex2D(_MainTex, i.uv);
                float2 center = (_RadialBlurParams.xy == float2(0,0)) ? float2(0.5, 0.5) : _RadialBlurParams.xy;
                float2 dir = (center - i.uv) * (radius * 0.02);
                float4 sum = 0;
                [unroll] for (int k = 0; k < 6; k++) sum += tex2D(_MainTex, i.uv + dir * k);
                return sum / 6.0;
            }
            ENDCG
        }
    }
    FallBack Off
}
