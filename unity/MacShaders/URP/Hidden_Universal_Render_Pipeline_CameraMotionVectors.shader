// Mac Metal reconstruction of Hidden/Universal Render Pipeline/CameraMotionVectors.
Shader "Hidden/Universal Render Pipeline/CameraMotionVectors"
{
    SubShader
    {
        Pass
        {
            Name "Camera Motion Vectors"
            Cull Off ZWrite On ZTest LEqual
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"
            struct v2f { float4 pos : SV_POSITION; };
            v2f vert(uint id : SV_VertexID) { v2f o; float2 uv = float2((id << 1) & 2, id & 2); o.pos = float4(uv * 2.0 - 1.0, 0.0, 1.0); return o; }
            float4 frag(v2f i) : SV_Target { return float4(0.0, 0.0, 0.0, 1.0); }
            ENDCG
        }
    }
    FallBack Off
}
