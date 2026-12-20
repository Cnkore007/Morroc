// Mac Metal reconstruction of HappyEngine/UIBlock (b27aef35c2b67c45.bundle).
Shader "HappyEngine/UIBlock"
{
    Properties
    {
        [Enum(UnityEngine.Rendering.CompareFunction)] _ZTest ("ZTest", Float) = 4
    }
    SubShader
    {
        Pass
        {
            Cull Off
            ZWrite On
            ZTest [_ZTest]
            ColorMask 0
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            float4 vert(float4 vertex : POSITION) : SV_POSITION { return UnityObjectToClipPos(vertex); }
            fixed4 frag() : SV_Target { return 0; }
            ENDCG
        }
    }
    FallBack Off
}
