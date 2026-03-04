Shader "MasterProject/URP_MonteCarlo_PBR"
{
    Properties
    {
        _BaseColor ("Base Color", Color) = (1,1,1,1)
        _Metallic  ("Metallic", Range(0,1)) = 0
        _Roughness ("Roughness", Range(0.05,1)) = 0.5
        _SampleCount ("MC Sample Count", Range(1,64)) = 16
        _BaseMap("Base Map",2D) = "white"{}
    }

    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" }

        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode"="UniversalForward" }

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS   : NORMAL;
                float uv : TEXCOORD0;
            };

            struct Varyings
            {
                float4 positionHCS : SV_POSITION;
                float3 normalWS    : TEXCOORD2;
                float3 positionWS  : TEXCOORD3;
                float uv : TEXCOORD1;
            };
             SAMPLER(sampler_BaseMap);

            CBUFFER_START(UnityPerMaterial)
                float4 _BaseColor;
                float _Metallic;
                float _Roughness;
                int   _SampleCount;
                Texture2D _BaseMap;
            CBUFFER_END

            // ------------------------------
            // Hammersley 序列
            // ------------------------------
            float RadicalInverse_VdC(uint bits)
            {
                bits = (bits << 16) | (bits >> 16);
                bits = ((bits & 0x55555555u) << 1) | ((bits & 0xAAAAAAAAu) >> 1);
                bits = ((bits & 0x33333333u) << 2) | ((bits & 0xCCCCCCCCu) >> 2);
                bits = ((bits & 0x0F0F0F0Fu) << 4) | ((bits & 0xF0F0F0F0u) >> 4);
                bits = ((bits & 0x00FF00FFu) << 8) | ((bits & 0xFF00FF00u) >> 8);
                return float(bits) * 2.3283064365386963e-10;
            }

            float2 Hammersley(uint i, uint N)
            {
                return float2(float(i)/float(N), RadicalInverse_VdC(i));
            }

            // ------------------------------
            // GGX 重要性采样
            // ------------------------------
            float3 ImportanceSampleGGX(float2 Xi, float3 N, float roughness)
            {
                float a = roughness * roughness;

                float phi = 2.0 * PI * Xi.x;
                float cosTheta = sqrt((1.0 - Xi.y) / (1.0 + (a*a - 1.0) * Xi.y));
                float sinTheta = sqrt(1.0 - cosTheta * cosTheta);

                float3 H;
                H.x = cos(phi) * sinTheta;
                H.y = sin(phi) * sinTheta;
                H.z = cosTheta;

                float3 up = abs(N.z) < 0.999 ? float3(0,0,1) : float3(1,0,0);
                float3 tangent = normalize(cross(up, N));
                float3 bitangent = cross(N, tangent);

                return normalize(tangent * H.x + bitangent * H.y + N * H.z);
            }

            // ------------------------------
            // Fresnel (Schlick)
            // ------------------------------
            float3 FresnelSchlick(float cosTheta, float3 F0)
            {
                return F0 + (1.0 - F0) * pow(1.0 - cosTheta, 5.0);
            }

            Varyings vert (Attributes v)
            {
                Varyings o;
                o.positionWS = TransformObjectToWorld(v.positionOS.xyz);
                o.positionHCS = TransformWorldToHClip(o.positionWS);
                o.normalWS = normalize(TransformObjectToWorldNormal(v.normalOS));
                o.uv = v.uv;
                return o;
            }

            half4 frag (Varyings i) : SV_Target
            {
                float3 N = normalize(i.normalWS);
                float3 V = normalize(_WorldSpaceCameraPos - i.positionWS);

                Light mainLight = GetMainLight();
                float3 L = normalize(mainLight.direction);
                float3 radiance = mainLight.color;

                float3 F0 = lerp(0.04.xxx, _BaseColor.rgb, _Metallic);

                float3 specular = 0;

                for (uint s = 0; s < _SampleCount; s++)
                {
                    float2 Xi = Hammersley(s, _SampleCount);
                    float3 H = ImportanceSampleGGX(Xi, N, _Roughness);
                    float3 Ls = normalize(2.0 * dot(V, H) * H - V);

                    float NoL = saturate(dot(N, Ls));
                    float NoV = saturate(dot(N, V));
                    float VoH = saturate(dot(V, H));

                    if (NoL > 0)
                    {
                        float3 F = FresnelSchlick(VoH, F0);
                        specular += F * NoL;
                    }
                }

                specular /= max(1, _SampleCount);
                float4 albedo = SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, i.uv);
                float3 color = specular * radiance + albedo.rgb * _BaseColor.rgb ;
                return float4(color, 1);
            }
            ENDHLSL
        }
    }
}
