// Mac Metal reconstruction of Base/RoThreeWater (b27aef35c2b67c45.bundle).
// Aligns render state (Queue=Transparent-1, Cull Back, ZWrite Off, ZTest LEqual)
// and declares official water properties so stored colors/textures bind cleanly
// without stretching _CausticTex across large baked water planes.
Shader "Base/RoThreeWater"
{
    Properties
    {
        _Water01 ("Water 01", Vector) = (1,1,0,0)
        _LihgtDirection ("Light Direction", Vector) = (0.4,0.8,0.4,0)
        _Distort ("Distort", Range(0,1)) = 0.05
        _SpecularColor ("Specular Color", Color) = (1,1,1,1)
        _SpecularIntensity ("Specular Intensity", Range(0,10)) = 0.5
        _SpecularSmoothness ("Specular Smoothness", Range(1,256)) = 32
        _WaterColor ("Water Color", Color) = (0.2,0.45,0.65,0.6)
        _LowWaterColor ("Low Water Color", Color) = (0.08,0.18,0.32,0.8)
        _DepthFade ("Depth Fade", Range(0,20)) = 2.0
        _NormalTex ("Normal Tex", 2D) = "bump" {}
        _NormalScale ("Normal Scale", Range(0,2)) = 0.2
        _UseWaterCaustic ("Use Water Caustic", Float) = 0
        _CausticTex ("Caustic Tex", 2D) = "black" {}
        _CausticIntensity ("Caustic Intensity", Range(0,5)) = 0.3
        _HeightCaustic ("Height Caustic", Float) = 1
        _FoamColor ("Foam Color", Color) = (1,1,1,0.5)
        _MainTex ("Texture", 2D) = "white" {}
        _Color ("Tint", Color) = (1,1,1,1)
        _BoxMin ("Box Min", Vector) = (0,0,0,0)
        _BoxMax ("Box Max", Vector) = (0,0,0,0)
        _BoxPosition ("Box Position", Vector) = (0,0,0,0)
    }
    SubShader
    {
        Tags { "Queue"="Transparent-1" "RenderPipeline"="UniversalPipeline" "RenderType"="Transparent" "IgnoreProjector"="True" }
        LOD 200
        Pass
        {
            Cull Back
            ZWrite Off
            ZTest LEqual
            Blend SrcAlpha OneMinusSrcAlpha
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fog
            #include "UnityCG.cginc"

            sampler2D _MainTex;
            sampler2D _CausticTex;
            fixed4 _Color;
            fixed4 _WaterColor;
            fixed4 _LowWaterColor;
            fixed4 _SpecularColor;
            float _SpecularIntensity;
            float _SpecularSmoothness;
            float4 _LihgtDirection;
            float _UseWaterCaustic;
            float _CausticIntensity;

            struct appdata { float4 vertex : POSITION; float3 normal : NORMAL; float4 color : COLOR; float2 uv : TEXCOORD0; };
            struct v2f
            {
                float4 pos : SV_POSITION;
                float2 uv : TEXCOORD0;
                fixed4 color : COLOR;
                float3 normalWS : TEXCOORD1;
                float3 worldPos : TEXCOORD2;
                UNITY_FOG_COORDS(3)
            };

            v2f vert(appdata v)
            {
                v2f o;
                float4 wp = mul(unity_ObjectToWorld, v.vertex);
                o.worldPos = wp.xyz;
                o.pos = mul(UNITY_MATRIX_VP, wp);
                o.uv = v.uv;
                o.color = v.color;
                o.normalWS = UnityObjectToWorldNormal(v.normal);
                UNITY_TRANSFER_FOG(o, o.pos);
                return o;
            }

            fixed4 frag(v2f i) : SV_Target
            {
                float3 wCol = (dot(_WaterColor.rgb, _WaterColor.rgb) > 1e-4) ? _WaterColor.rgb : float3(0.18, 0.42, 0.62);
                float3 lowCol = (dot(_LowWaterColor.rgb, _LowWaterColor.rgb) > 1e-4) ? _LowWaterColor.rgb : wCol * 0.55;
                float3 tint = (dot(_Color.rgb, _Color.rgb) > 1e-4) ? _Color.rgb : float3(1, 1, 1);
                float3 vc = (dot(i.color.rgb, i.color.rgb) > 1e-4) ? i.color.rgb : float3(1, 1, 1);

                float3 N = normalize(i.normalWS + float3(0, 1e-5, 0));
                float3 V = normalize(_WorldSpaceCameraPos - i.worldPos + float3(0, 1e-5, 0));
                float3 L = (dot(_LihgtDirection.xyz, _LihgtDirection.xyz) > 1e-4) ? normalize(_LihgtDirection.xyz) : normalize(float3(0.4, 0.8, 0.4));
                float fresnel = pow(saturate(1.0 - saturate(dot(N, V))), 3.0);

                float3 rgb = lerp(wCol, lowCol, 0.25) * tint * vc;
                if (_UseWaterCaustic > 0.5 && _CausticIntensity > 1e-4)
                {
                    float2 cUv1 = i.worldPos.xz * 0.08 + float2(_Time.y * 0.03, _Time.y * 0.02);
                    float2 cUv2 = i.worldPos.xz * 0.11 - float2(_Time.y * 0.025, _Time.y * 0.015);
                    float cVal = (tex2D(_CausticTex, cUv1).r + tex2D(_CausticTex, cUv2).r) * 0.5;
                    rgb += cVal * saturate(_CausticIntensity * 0.2) * float3(0.85, 0.95, 1.0);
                }

                float3 H = normalize(L + V);
                float spec = pow(saturate(dot(N, H)), max(_SpecularSmoothness, 4.0)) * saturate(_SpecularIntensity) * 0.35;
                rgb += _SpecularColor.rgb * spec;

                float baseAlpha = (_WaterColor.a > 0.01) ? _WaterColor.a : 0.45;
                float alpha = saturate(lerp(baseAlpha * 0.75, 0.82, fresnel));
                fixed4 col = fixed4(rgb, alpha);
                UNITY_APPLY_FOG(i.fogCoord, col);
                return col;
            }
            ENDCG
        }
    }
    FallBack Off
}
