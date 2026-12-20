# Mac Metal Replacement Shaders

本目录收录 **79** 个针对 macOS Metal 还原/编写的 `.shader` 文件（不含 AssetRipper 导出的 dummy 壳），覆盖运行报告中的 `65/65` 个原 DXBC-only Shader，并补齐了被 AssetRipper dummy 遮蔽的关键 Shader，按渲染域分层存放：

- `UI/`（20）— `HudUberSDF`、`UberUI/Main`、`UberFx/Particle`（含 Soft Mask）、`UI/Default`、`UI/Default Ex`、`UI/VTDrawTexture`、`Spine/SkeletonGraphic*`、`TextMeshPro/Distance Field`（含 Soft Mask 与 Mobile/Distance Field）等
- `Scene/`（14）— `GPUDrivenTerrainAtlas*`（含 Lightmap/Shadowmask）、`ModelGrass*`（含 `_WIND_ON`、`LIGHTMAP_ON`、`_GRASS_BLEND_ON`）、`ModelTree_Grow`、`CloudSea`、`RoThreeWater`、`PlanarReflection`（`_skyboxMap` Cube 对齐）、`SkyBox`、`Skybox/Cubemap`、`LightDepth*`、`TerrainEngine/Details/*`
- `Character/`（13）— `ModelObject*`（纯 `HLSLPROGRAM` 兼容 SRP Batcher / `BatchRendererGroup`）、`ROMeta/3DCharacter/ShowBase`（原生读取 `_BaseMap`）、`ModelCrystal`、`ModelUnlit`、`OutlineShader`、`AuraUV2Outline`、`UV2Outline`、`ModelShadowShader*`、`ExtraRender2DShader`
- `PostFX/`（14）— `PostUber`（含 Bloom/Tint/Vignette）、`BloomPost`、`Fxaa`、`LutBuilder`、`RadialBlur`、`SobelScreenRim`、`DualKawaseBlur` 及 `PostFX/Universal Render Pipeline/*`
- `URP/`（18）— `Hidden/Universal Render Pipeline/*`、`Hidden/Universal/*`、`Jaihk662/OSP/*`、`FinalPost`、`Scaling Setup`

同步到 Unity 工程时，`scripts/build_mac.sh` 会通过 `rsync` 保留子目录结构镜像到 `Assets/Resources/MacShaders/`，运行时由 `MetalShaderRegistry` 通过 `Resources.LoadAll<Shader>("MacShaders")` 递归加载。
