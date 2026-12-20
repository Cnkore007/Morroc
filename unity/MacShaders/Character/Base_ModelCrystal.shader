// Mac replacement for "Base/ModelCrystal": original has no Metal variant in the VFS
// bundles and no source in the extracted project. Declares the original
// material property names (from runtime shaderprops dump) so stored
// texture/color values bind directly after MacPlatformFix swaps the shader.
Shader "Base/ModelCrystal"
{
    Properties
    {
        _MainTex ("Texture", 2D) = "white" {}
        _Mix_tex ("Mix Tex", 2D) = "white" {}
        _Nebula_tex ("Nebula Tex", 2D) = "black" {}
        _Color ("Tint", Color) = (1,1,1,1)
        _Fresnel_Col ("Fresnel Color", Color) = (1,1,1,1)
        _Translucent_Col ("Translucent Color", Color) = (1,1,1,1)
    }
    SubShader
    {
        Tags { "Queue"="Transparent" "RenderType"="Transparent" "IgnoreProjector"="True" }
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
            sampler2D _MainTex; sampler2D _Mix_tex; sampler2D _Nebula_tex; fixed4 _Color; fixed4 _Fresnel_Col; fixed4 _Translucent_Col;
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
                fixed4 mixTex = tex2D(_Mix_tex, i.uv);
                fixed4 neb = tex2D(_Nebula_tex, i.uv);
                float fres = 1.0 - saturate(dot(normalize(i.normal), normalize(i.viewDir)));
                fixed4 col = (mixTex + neb * 0.5) * _Translucent_Col * _Color * i.color;
                col.rgb += fres * _Fresnel_Col.rgb * 0.35;
                col.a = saturate(mixTex.a * 0.85 + fres * 0.3);
                UNITY_APPLY_FOG(i.fogCoord, col);
                return col;
            }
            ENDCG
        }
    }
    FallBack Off
}
