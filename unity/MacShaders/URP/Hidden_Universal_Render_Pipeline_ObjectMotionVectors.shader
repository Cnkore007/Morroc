// Mac Metal reconstruction of Hidden/Universal Render Pipeline/ObjectMotionVectors.
Shader "Hidden/Universal Render Pipeline/ObjectMotionVectors"
{
    SubShader
    {
        Pass
        {
            Name "Object Motion Vectors"
            Tags { "LightMode"="MotionVectors" }
            Cull Back ZWrite On ZTest LEqual
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            struct v2f { float4 pos : SV_POSITION; };
            v2f vert(appdata_base v) { v2f o; o.pos = UnityObjectToClipPos(v.vertex); return o; }
            float4 frag(v2f i) : SV_Target { return float4(0.0, 0.0, 0.0, 1.0); }
            ENDCG
        }
    }
    FallBack Off
}
