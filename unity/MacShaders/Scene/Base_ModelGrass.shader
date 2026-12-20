// Reconstructed for macOS Metal from official DXBC (Base/ModelGrass,
// b27aef35c2b67c45.bundle). Replaces AssetRipper DummyShaderTextExporter stub
// with exact waving vertex math, alpha cutout, SH ambient + main light, and DepthOnly pass.
Shader "Base/ModelGrass"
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
        Tags
        {
            "Queue"="Geometry+200"
            "IgnoreProjector"="True"
            "RenderPipeline"="UniversalPipeline"
            "RenderType"="Grass"
            "UniversalMaterialType"="SimpleLit"
        }
        LOD 200

        Pass
        {
            Name "ForwardLit"
            Cull Off
            ZWrite On
            ZTest LEqual

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fog
            #pragma multi_compile_instancing
            #include "UnityCG.cginc"

            sampler2D _MainTex;
            float4 _WavingTint;
            float4 _WaveAndDistance;
            float _Cutoff;
            float4 _CameraPosition;
            float4 _MainLightPosition;
            float4 _MainLightColor;

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                float4 color : COLOR;
                float2 uv : TEXCOORD0;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                float2 uv : TEXCOORD0;
                float3 sh : TEXCOORD1;
                float3 normalWS : TEXCOORD2;
                float4 color : TEXCOORD3;
                UNITY_FOG_COORDS(4)
            };

            inline float3 ApplyGrassWave(float4 v, float colorAlpha)
            {
                float4 waveXSize = float4(0.012, 0.02, 0.06, 0.024) * _WaveAndDistance.y;
                float4 waveZSize = float4(0.006, 0.02, 0.02, 0.05) * _WaveAndDistance.y;
                float4 waveSpeed = float4(1.2, 2.0, 1.6, 4.8);
                float4 waves = v.x * waveXSize + v.z * waveZSize + _WaveAndDistance.x * waveSpeed;
                float4 s = sin(frac(waves) * 6.2831853 - 3.14159265);
                s = s * s;
                s = s * s;
                float4 waveAmount = colorAlpha * _WaveAndDistance.z * s;
                float dx = dot(waveAmount, float4(0.024, 0.04, -0.12, 0.096)) * _WaveAndDistance.z;
                float dz = dot(waveAmount, float4(0.006, 0.02, -0.02, 0.1)) * _WaveAndDistance.z;
                return float3(v.x - dx, v.y, v.z - dz);
            }

            v2f vert(appdata v)
            {
                v2f o;
                UNITY_SETUP_INSTANCE_ID(v);
                float3 waved = ApplyGrassWave(v.vertex, v.color.a);
                float3 wp = mul(unity_ObjectToWorld, float4(waved, 1.0)).xyz;
                float3 nWS = UnityObjectToWorldNormal(v.normal);
                float fade = 1.0;
                if (_CameraPosition.w > 1e-4)
                {
                    float3 diff = waved - _CameraPosition.xyz;
                    fade = saturate(2.0 * (_WaveAndDistance.w - dot(diff, diff)) * _CameraPosition.w);
                }

                o.pos = UnityWorldToClipPos(wp);
                o.uv = v.uv;
                o.normalWS = nWS;
                o.sh = max(ShadeSH9(float4(nWS, 1.0)), float3(0.0, 0.0, 0.0));
                o.color = float4(v.color.rgb, fade);
                UNITY_TRANSFER_FOG(o, o.pos);
                return o;
            }

            float4 frag(v2f i) : SV_Target
            {
                float4 tex = tex2D(_MainTex, i.uv);
                clip(tex.a - _Cutoff);
                float3 albedo = tex.rgb * i.color.rgb;
                float3 L = _MainLightPosition.xyz;
                float3 Lcol = _MainLightColor.rgb;
                if (dot(L, L) < 1e-4) L = normalize(float3(0.4, 0.82, 0.35));
                if (dot(Lcol, Lcol) < 1e-4) Lcol = float3(1.0, 0.96, 0.88);
                float ndl = saturate(dot(normalize(i.normalWS), L));
                float3 ambient = (dot(i.sh, i.sh) > 1e-4) ? i.sh : float3(0.35, 0.38, 0.42);
                float4 col = float4(albedo * (ambient + Lcol * (ndl * 0.7 + 0.3)), tex.a * i.color.a);
                UNITY_APPLY_FOG(i.fogCoord, col);
                return col;
            }
            ENDCG
        }

        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode"="DepthOnly" }
            Cull Off
            ZWrite On
            ZTest LEqual
            ColorMask 0

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_instancing
            #include "UnityCG.cginc"

            sampler2D _MainTex;
            float4 _WaveAndDistance;
            float _Cutoff;

            struct appdata { float4 vertex : POSITION; float4 color : COLOR; float2 uv : TEXCOORD0; UNITY_VERTEX_INPUT_INSTANCE_ID };
            struct v2f { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; };

            v2f vert(appdata v)
            {
                v2f o;
                UNITY_SETUP_INSTANCE_ID(v);
                o.pos = UnityObjectToClipPos(v.vertex);
                o.uv = v.uv;
                return o;
            }
            float4 frag(v2f i) : SV_Target
            {
                clip(tex2D(_MainTex, i.uv).a - _Cutoff);
                return 0;
            }
            ENDCG
        }
    }
    FallBack Off
}
