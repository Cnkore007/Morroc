// Mac replacement for "Base/ROMeta_PlanarReflection": original has no Metal variant in the VFS
// bundles and no source in the extracted project. Declares the original
// material property names (from runtime shaderprops dump) so stored
// texture/color values bind directly after MacPlatformFix swaps the shader.
Shader "Base/ROMeta_PlanarReflection"
{
    Properties
    {
        _BaseColor ("Base Color", Color) = (1,1,1,1)
        _DistortMap ("Distort Map", 2D) = "white" {}
        _Speed_X ("Speed X", Float) = 0
        _Speed_Y ("Speed Y", Float) = 0
        _skyboxMap ("Skybox Map", Cube) = "black" {}
        _ReflectionMapAlpha ("Reflection Map Alpha", Range(0,1)) = 0.35
        _MipMapStrength ("MipMap Strength", Range(0,10)) = 0
        _EnableBoxBlur ("Enable Box Blur", Float) = 0
        _BlurSize ("Blur Size", Range(0,1)) = 0
        _DepthFade ("Depth Fade", Range(0,1)) = 0
    }
    SubShader
    {
        Tags { "Queue"="Transparent" "RenderPipeline"="UniversalPipeline" "RenderType"="Transparent" "IgnoreProjector"="True" }
        LOD 200
        Pass
        {
            Cull Off
            ZWrite Off
            Blend SrcAlpha OneMinusSrcAlpha
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fog
            #include "UnityCG.cginc"
            struct appdata { float4 vertex : POSITION; float3 normal : NORMAL; float4 color : COLOR; float2 uv : TEXCOORD0; };
            struct v2f { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; fixed4 color : COLOR; float3 normal : TEXCOORD1; float3 viewDir : TEXCOORD2; UNITY_FOG_COORDS(3) };
            sampler2D _DistortMap; samplerCUBE _skyboxMap; fixed4 _BaseColor; float _ReflectionMapAlpha;
            v2f vert(appdata v)
            {
                v2f o;
                o.pos = UnityObjectToClipPos(v.vertex);
                o.uv = v.uv;
                o.color = v.color;
                o.normal = UnityObjectToWorldNormal(v.normal);
                o.viewDir = WorldSpaceViewDir(v.vertex);
                UNITY_TRANSFER_FOG(o, o.pos);
                return o;
            }
            fixed4 frag(v2f i) : SV_Target
            {
                float3 n = normalize(i.normal + float3(0, 1e-5, 0));
                float3 v = normalize(i.viewDir + float3(0, 1e-5, 0));
                float3 r = reflect(-v, n);
                fixed4 col = texCUBE(_skyboxMap, r) * _BaseColor * i.color;
                col.a *= saturate(_ReflectionMapAlpha);
                UNITY_APPLY_FOG(i.fogCoord, col);
                return col;
            }
            ENDCG
        }
    }
    FallBack Off
}
