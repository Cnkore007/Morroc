// Reconstructed for macOS Metal from official metadata (Base/SkyBox,
// b27aef35c2b67c45.bundle). Renders atmospheric Rayleigh/Mie horizon-to-zenith
// sky gradient instead of falling back to an empty grey Skybox/Cubemap.
Shader "Base/SkyBox"
{
    Properties
    {
        _BetaR ("BetaR", Vector) = (0.0020456, 0.0063051, 0.0228214, 0)
        _BetaM ("BetaM", Vector) = (0.0041753, 0.0049899, 0.0060187, 0)
        _SkyColor ("Sky Color", Color) = (0.2, 0.6, 1.4, 1)
        _HorizonColor ("Horizon Color", Color) = (0.43, 0.47, 0.5, 1)
        _HorizonPos ("Horizon Pos", Range(0, 1)) = 0.2
        _ZenithColor ("Zenith Color", Color) = (0.00532, 0.00707, 0.001, 1)
        _ZenithPos ("Zenith Pos", Range(0, 5)) = 0.5
    }
    SubShader
    {
        Tags { "Queue"="Background" "RenderType"="Background" "PreviewType"="Skybox" }
        Cull Off ZWrite Off

        Pass
        {
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"

            float4 _BetaR;
            float4 _BetaM;
            float4 _SkyColor;
            float4 _HorizonColor;
            float _HorizonPos;
            float4 _ZenithColor;
            float _ZenithPos;
            float4 _MainLightPosition;
            float4 _MainLightColor;

            struct appdata { float4 vertex : POSITION; };
            struct v2f { float4 pos : SV_POSITION; float3 dir : TEXCOORD0; };

            v2f vert(appdata v)
            {
                v2f o;
                o.pos = UnityObjectToClipPos(v.vertex);
                o.dir = v.vertex.xyz;
                return o;
            }

            float4 frag(v2f i) : SV_Target
            {
                float3 d = normalize(i.dir);
                float h = saturate(d.y);
                float3 sky = (_SkyColor.r + _SkyColor.g + _SkyColor.b > 1e-4) ? _SkyColor.rgb : float3(0.28, 0.56, 0.95);
                float3 hor = (_HorizonColor.r + _HorizonColor.g + _HorizonColor.b > 1e-4) ? _HorizonColor.rgb : float3(0.72, 0.80, 0.90);
                float3 zen = (_ZenithColor.r + _ZenithColor.g + _ZenithColor.b > 1e-4) ? _ZenithColor.rgb : float3(0.12, 0.28, 0.62);

                float tZen = pow(h, max(_ZenithPos, 0.25));
                float tHor = exp(-abs(d.y) * max(1.0 / max(_HorizonPos, 0.05), 1.0));
                float3 col = lerp(sky, zen * 3.0 + sky * 0.35, tZen);
                col = lerp(col, hor, saturate(tHor));

                float3 L = _MainLightPosition.xyz;
                if (dot(L, L) > 1e-4)
                {
                    float sunDot = saturate(dot(d, normalize(L)));
                    float mie = pow(sunDot, 16.0) * 0.35 + pow(sunDot, 256.0) * 1.5;
                    float3 lcol = (dot(_MainLightColor.rgb, _MainLightColor.rgb) > 1e-4) ? _MainLightColor.rgb : float3(1.0, 0.95, 0.85);
                    col += lcol * mie;
                }
                return float4(saturate(col), 1.0);
            }
            ENDCG
        }
    }
    FallBack Off
}
