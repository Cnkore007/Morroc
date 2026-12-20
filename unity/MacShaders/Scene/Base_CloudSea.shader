// Reconstructed for macOS Metal from official DXBC (Base/CloudSea,
// b27aef35c2b67c45.bundle). Replaces AssetRipper DummyShaderTextExporter stub
// with dual-sin vertex waves, dual-phase flowmap advection, parallax raymarch
// (_Step), brightness/contrast grading, and fog.
Shader "Base/CloudSea"
{
    Properties
    {
        _BaseMap ("Base Map", 2D) = "white" {}
        _Brightness ("Brightness", Float) = 1
        _Contrast ("Contrast", Float) = 1
        _HeightDisplacement ("Displacement Amount", Range(0, 1)) = 0.15
        _HeightAmount ("Turbulence Amount", Range(0, 2)) = 1
        _HeightTileSpeed ("Turbulence Tile&Speed", Vector) = (1, 1, 0.05, 0)
        _Step ("Step", Range(1, 6)) = 6
        _FlowMap ("Flow Map", 2D) = "white" {}
        _flowSpeed ("Flow Speed", Range(0, 2)) = 0.5
        _Color ("Shadow Color", Color) = (1, 1, 1, 1)
        _SinAmplitude ("Sin Amplitude", Range(0, 5)) = 0.002
        _SinFrequency ("Sin Frequency", Range(0, 100)) = 30
        _SinAmplitude2 ("Sin Amplitude 2", Range(0, 5)) = 0.00225
        _SinFrequency2 ("Sin Frequency 2", Range(0, 100)) = 50
        _CutAlpha ("CutOff Alpha", Range(1, 5)) = 1
        _CutOff ("CutOff", Range(0, 0.5)) = 0.1
    }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        LOD 300
        Pass
        {
            Cull Back
            ZWrite On
            ZTest LEqual

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fog
            #include "UnityCG.cginc"

            sampler2D _BaseMap; float4 _BaseMap_ST;
            sampler2D _FlowMap; float4 _FlowMap_ST;
            float _Brightness;
            float _Contrast;
            float _HeightDisplacement;
            float _HeightAmount;
            float4 _HeightTileSpeed;
            float _Step;
            float _flowSpeed;
            float4 _Color;
            float _SinAmplitude;
            float _SinFrequency;
            float _SinAmplitude2;
            float _SinFrequency2;
            float _CutAlpha;
            float _CutOff;

            struct appdata
            {
                float4 vertex : POSITION;
                float2 uv : TEXCOORD0;
                float3 normal : NORMAL;
                float4 tangent : TANGENT;
                float4 color : COLOR;
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                float4 uv : TEXCOORD0; // xy = base uv, zw = flow uv
                float3 normalWS : TEXCOORD1;
                float3 viewDirTS : TEXCOORD2;
                float4 color : TEXCOORD3;
                UNITY_FOG_COORDS(4)
            };

            v2f vert(appdata v)
            {
                v2f o;
                float4 p = v.vertex;
                float wave = sin(p.z * _SinFrequency2 + _Time.y * 0.8) * _SinAmplitude2
                           + sin(p.x * _SinFrequency + _Time.y) * _SinAmplitude;
                p.y += wave;

                float3 nWS = UnityObjectToWorldNormal(v.normal);
                float3 tWS = normalize(mul((float3x3)unity_ObjectToWorld, v.tangent.xyz));
                float3 bWS = cross(nWS, tWS) * v.tangent.w;
                float3 wpOrig = mul(unity_ObjectToWorld, v.vertex).xyz;
                float3 vDir = _WorldSpaceCameraPos - wpOrig;

                o.uv = float4(v.uv, v.uv * _FlowMap_ST.xy);
                o.normalWS = nWS;
                o.viewDirTS = float3(dot(tWS, vDir), dot(bWS, vDir), dot(nWS, vDir));
                o.color = v.color;
                o.pos = UnityObjectToClipPos(p);
                UNITY_TRANSFER_FOG(o, o.pos);
                return o;
            }

            float4 frag(v2f i) : SV_Target
            {
                float3 viewTS = normalize(-i.viewDirTS);
                float zBias = sin(_Time.y * 0.5) * 0.06 + 0.36;
                float3 rayDir = float3(viewTS.xy * _HeightDisplacement, abs(viewTS.z) + zBias);

                float2 flowSample = tex2D(_FlowMap, i.uv.xy * _FlowMap_ST.xy + _FlowMap_ST.zw).rg * 2.0 - 1.0;
                flowSample = (abs(flowSample) < 0.01) ? float2(0.0, 0.0) : flowSample;

                float p0 = frac((_Time.y * 0.5 + 1.5707963) * 0.31830989) * 3.14159265;
                float p1 = frac((_Time.y * 0.5 + 3.14159265) * 0.31830989) * 3.14159265;
                float blend = sin(_Time.y - 1.5707963) * 0.5 + 0.5;

                float2 baseUV = i.uv.xy * _BaseMap_ST.xy + _BaseMap_ST.zw + frac(_Time.y * _HeightTileSpeed.zw);
                float2 uvA = baseUV + flowSample * (p0 * _flowSpeed);
                float2 uvB = baseUV + flowSample * (p1 * _flowSpeed);

                float4 cA = tex2D(_BaseMap, uvA);
                float4 cB = tex2D(_BaseMap, uvB);
                float hMid = lerp(cA.a, cB.a, blend) * _HeightAmount;

                float2 turbUV = i.uv.xy * _HeightTileSpeed.xy - frac(_Time.y * _HeightTileSpeed.zw);
                float turb = tex2D(_FlowMap, turbUV).b;
                float3 stepRay = normalize(rayDir);
                int steps = clamp((int)round(_Step), 1, 6);
                float3 dRay = rayDir / (rayDir.z * (float)(steps + 1));

                float3 curA = float3(uvA, 0.0) + stepRay * (hMid * turb);
                float3 curB = float3(uvB, 0.0) + stepRay * (hMid * turb);

                [loop]
                for (int s = 0; s < steps; s++)
                {
                    float hA = 1.0 - tex2D(_BaseMap, curA.xy).a * hMid;
                    if (hA >= curA.z) curA += dRay;
                    float hB = 1.0 - tex2D(_BaseMap, curB.xy).a * hMid;
                    if (hB >= curB.z) curB += dRay;
                }

                float3 halfStep = dRay;
                [loop]
                for (int r = 0; r < steps; r++)
                {
                    halfStep *= 0.5;
                    float hA = 1.0 - tex2D(_BaseMap, curA.xy).a * hMid;
                    curA += halfStep * sign(hA - curA.z);
                    float hB = 1.0 - tex2D(_BaseMap, curB.xy).a * hMid;
                    curB += halfStep * sign(hB - curB.z);
                }

                float3 colA = tex2D(_BaseMap, curA.xy).rgb * _Color.rgb;
                float3 colB = tex2D(_BaseMap, curB.xy).rgb * _Color.rgb;
                float3 rgb = lerp(colA, colB, blend);

                float lum = dot(rgb, float3(0.22, 0.707, 0.071));
                rgb = lerp(_Color.rgb, float3(1.0, 1.0, 1.0), lum);
                rgb = max(rgb * _Brightness, 1e-5);
                rgb = saturate(pow(rgb, max(_Contrast, 0.01)));

                float4 outCol = float4(rgb, 1.0);
                UNITY_APPLY_FOG(i.fogCoord, outCol);
                return outCol;
            }
            ENDCG
        }
    }
    FallBack Off
}
