// Mac Metal reconstruction of Jaihk662/OSP/DepthDownsample (b27aef35c2b67c45.bundle).
Shader "Jaihk662/OSP/DepthDownsample"
{
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" }
        CGINCLUDE
        #include "UnityCG.cginc"
        sampler2D _CameraDepthTexture;
        sampler2D _MainTex;
        struct v2f { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; };
        v2f vert(appdata_img v) { v2f o; o.pos = UnityObjectToClipPos(v.vertex); o.uv = v.texcoord; return o; }
        ENDCG
        Pass
        {
            Name "CopyDepth"
            Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            float4 frag(v2f i) : SV_Target { float d = tex2D(_CameraDepthTexture, i.uv).r; return float4(d, d, d, 1.0); }
            ENDCG
        }
        Pass
        {
            Name "CopyTex"
            Cull Off ZWrite On ZTest Always
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            float4 frag(v2f i) : SV_Target { return tex2D(_MainTex, i.uv); }
            ENDCG
        }
    }
    FallBack Off
}
