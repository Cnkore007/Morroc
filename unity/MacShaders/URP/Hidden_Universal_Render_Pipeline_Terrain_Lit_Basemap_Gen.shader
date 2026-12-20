// Mac Metal reconstruction of Hidden/Universal Render Pipeline/Terrain/Lit (Basemap Gen).
Shader "Hidden/Universal Render Pipeline/Terrain/Lit (Basemap Gen)"
{
    Properties
    {
        _NumLayersCount ("NumLayersCount", Float) = 4
        _Control ("Control", 2D) = "red" {}
        _Splat0 ("Splat0", 2D) = "white" {}
        _Splat1 ("Splat1", 2D) = "white" {}
        _Splat2 ("Splat2", 2D) = "white" {}
        _Splat3 ("Splat3", 2D) = "white" {}
        _Mask0 ("Mask0", 2D) = "white" {}
        _Mask1 ("Mask1", 2D) = "white" {}
        _Mask2 ("Mask2", 2D) = "white" {}
        _Mask3 ("Mask3", 2D) = "white" {}
        _Metallic0 ("Metallic0", Range(0, 1)) = 0
        _Metallic1 ("Metallic1", Range(0, 1)) = 0
        _Metallic2 ("Metallic2", Range(0, 1)) = 0
        _Metallic3 ("Metallic3", Range(0, 1)) = 0
        _Smoothness0 ("Smoothness0", Range(0, 1)) = 0
        _Smoothness1 ("Smoothness1", Range(0, 1)) = 0
        _Smoothness2 ("Smoothness2", Range(0, 1)) = 0
        _Smoothness3 ("Smoothness3", Range(0, 1)) = 0
    }
    SubShader
    {
        CGINCLUDE
        #include "UnityCG.cginc"
        sampler2D _Control, _Splat0, _Splat1, _Splat2, _Splat3;
        float _Smoothness0, _Smoothness1, _Smoothness2, _Smoothness3;
        float _Metallic0, _Metallic1, _Metallic2, _Metallic3;
        struct v2f { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; };
        v2f vert(appdata_img v) { v2f o; o.pos = UnityObjectToClipPos(v.vertex); o.uv = v.texcoord; return o; }
        ENDCG
        Pass
        {
            Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            float4 frag(v2f i) : SV_Target
            {
                float4 w = tex2D(_Control, i.uv);
                float3 col = w.r * tex2D(_Splat0, i.uv).rgb + w.g * tex2D(_Splat1, i.uv).rgb
                           + w.b * tex2D(_Splat2, i.uv).rgb + w.a * tex2D(_Splat3, i.uv).rgb;
                float sm = dot(w, float4(_Smoothness0, _Smoothness1, _Smoothness2, _Smoothness3));
                return float4(col, sm);
            }
            ENDCG
        }
        Pass
        {
            Cull Off ZWrite Off ZTest Always
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            float4 frag(v2f i) : SV_Target
            {
                float4 w = tex2D(_Control, i.uv);
                float mt = dot(w, float4(_Metallic0, _Metallic1, _Metallic2, _Metallic3));
                return float4(mt, mt, mt, 1.0);
            }
            ENDCG
        }
    }
    FallBack Off
}
