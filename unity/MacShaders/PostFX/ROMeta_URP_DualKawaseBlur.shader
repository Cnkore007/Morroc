// Mac Metal reconstruction of ROMeta/URP/DualKawaseBlur (b27aef35c2b67c45.bundle).
Shader "ROMeta/URP/DualKawaseBlur"
{
    Properties
    {
        _MainTex ("Texture", 2D) = "white" {}
        _Offset ("Blur Offset", Float) = 1.5
        _FLIP ("Flip Y", Float) = 0
    }
    SubShader
    {
        CGINCLUDE
        #include "UnityCG.cginc"
        sampler2D _MainTex; float4 _MainTex_TexelSize; float _Offset; float _FLIP;
        struct v2f { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; };
        v2f vert(appdata_img v)
        {
            v2f o;
            o.pos = UnityObjectToClipPos(v.vertex);
            float2 uv = v.texcoord;
            if (_FLIP > 0.5) uv.y = 1.0 - uv.y;
            o.uv = uv;
            return o;
        }
        ENDCG
        Pass
        {
            Name "DownSample"
            Cull Back ZWrite On ZTest LEqual
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment fragDown
            fixed4 fragDown(v2f i) : SV_Target
            {
                float2 o = _MainTex_TexelSize.xy * _Offset;
                fixed4 s = tex2D(_MainTex, i.uv) * 4.0;
                s += tex2D(_MainTex, i.uv - o);
                s += tex2D(_MainTex, i.uv + o);
                s += tex2D(_MainTex, i.uv + float2(o.x, -o.y));
                s += tex2D(_MainTex, i.uv + float2(-o.x, o.y));
                return s / 8.0;
            }
            ENDCG
        }
        Pass
        {
            Name "UpSample"
            Cull Back ZWrite On ZTest LEqual
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment fragUp
            fixed4 fragUp(v2f i) : SV_Target
            {
                float2 o = _MainTex_TexelSize.xy * _Offset;
                fixed4 s = 0;
                s += tex2D(_MainTex, i.uv + float2(-o.x * 2, 0));
                s += tex2D(_MainTex, i.uv + float2( o.x * 2, 0));
                s += tex2D(_MainTex, i.uv + float2(0, -o.y * 2));
                s += tex2D(_MainTex, i.uv + float2(0,  o.y * 2));
                s += tex2D(_MainTex, i.uv + float2(-o.x,  o.y)) * 2.0;
                s += tex2D(_MainTex, i.uv + float2( o.x,  o.y)) * 2.0;
                s += tex2D(_MainTex, i.uv + float2(-o.x, -o.y)) * 2.0;
                s += tex2D(_MainTex, i.uv + float2( o.x, -o.y)) * 2.0;
                return s / 12.0;
            }
            ENDCG
        }
    }
    FallBack Off
}
