// Mac Metal reconstruction of Hidden/TerrainEngine/Details/UniversalPipeline/BillboardWavingDoublePass.
Shader "Hidden/TerrainEngine/Details/UniversalPipeline/BillboardWavingDoublePass"
{
    Properties
    {
        _WavingTint ("Fade Color", Color) = (0.7, 0.6, 0.5, 0)
        _MainTex ("Base (RGB) Alpha (A)", 2D) = "white" {}
        _WaveAndDistance ("Wave and distance", Vector) = (12, 3.6, 1, 1)
        _Cutoff ("Cutoff", Float) = 0.5
    }
    SubShader
    {
        Tags { "Queue"="Geometry+200" "IgnoreProjector"="True" "RenderPipeline"="UniversalPipeline" "RenderType"="GrassBillboard" "UniversalMaterialType"="SimpleLit" }
        Pass
        {
            Cull Off ZWrite On ZTest LEqual
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fog
            #include "UnityCG.cginc"
            sampler2D _MainTex; float4 _MainTex_ST;
            float4 _WavingTint; float4 _WaveAndDistance; float _Cutoff;
            float4 _MainLightPosition; float4 _MainLightColor;
            struct appdata { float4 vertex : POSITION; float3 normal : NORMAL; float4 color : COLOR; float2 uv : TEXCOORD0; };
            struct v2f { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; float4 color : COLOR; float3 n : TEXCOORD1; UNITY_FOG_COORDS(2) };
            v2f vert(appdata v)
            {
                v2f o;
                float wave = sin(_Time.y * _WaveAndDistance.x * 0.2 + dot(v.vertex.xz, float2(0.4, 0.3))) * _WaveAndDistance.z * 0.08 * saturate(v.uv.y);
                float4 p = v.vertex; p.x += wave;
                o.pos = UnityObjectToClipPos(p);
                o.uv = TRANSFORM_TEX(v.uv, _MainTex);
                o.color = v.color;
                o.n = UnityObjectToWorldNormal(v.normal);
                UNITY_TRANSFER_FOG(o, o.pos);
                return o;
            }
            float4 frag(v2f i) : SV_Target
            {
                float4 c = tex2D(_MainTex, i.uv) * i.color;
                clip(c.a - _Cutoff);
                float3 L = dot(_MainLightPosition.xyz, _MainLightPosition.xyz) > 1e-4 ? _MainLightPosition.xyz : normalize(float3(0.4, 0.8, 0.35));
                float3 Lcol = dot(_MainLightColor.rgb, _MainLightColor.rgb) > 1e-4 ? _MainLightColor.rgb : float3(1.0, 0.96, 0.88);
                float ndl = saturate(dot(normalize(i.n), L));
                c.rgb *= (float3(0.35, 0.38, 0.42) + Lcol * (ndl * 0.75 + 0.25));
                UNITY_APPLY_FOG(i.fogCoord, c);
                return c;
            }
            ENDCG
        }
        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode"="DepthOnly" }
            Cull Off ZWrite On ZTest LEqual
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            sampler2D _MainTex; float _Cutoff;
            struct v2f { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; };
            v2f vert(appdata_base v) { v2f o; o.pos = UnityObjectToClipPos(v.vertex); o.uv = v.texcoord; return o; }
            float4 frag(v2f i) : SV_Target { clip(tex2D(_MainTex, i.uv).a - _Cutoff); return 0; }
            ENDCG
        }
        Pass
        {
            Name "DepthNormals"
            Tags { "LightMode"="DepthNormals" }
            Cull Off ZWrite On ZTest LEqual
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            sampler2D _MainTex; float _Cutoff;
            struct v2f { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; float3 n : TEXCOORD1; };
            v2f vert(appdata_base v) { v2f o; o.pos = UnityObjectToClipPos(v.vertex); o.uv = v.texcoord; o.n = UnityObjectToWorldNormal(v.normal); return o; }
            float4 frag(v2f i) : SV_Target { clip(tex2D(_MainTex, i.uv).a - _Cutoff); return float4(normalize(i.n) * 0.5 + 0.5, 0.0); }
            ENDCG
        }
    }
    FallBack Off
}
