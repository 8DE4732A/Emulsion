# 素材来源与第三方声明

## 授权范围

项目维护者在其有权授权的范围内，按 [MIT 许可证](LICENSE) 提供本仓库的代码、文档及下列项目素材。分发时请一并保留 `LICENSE` 中的版权声明和许可声明。

## 项目素材

| 素材 | 来源 |
| --- | --- |
| [内置滤镜](Resources/looks.json)引用的 6 个 `Resources/*.cube` 文件 | 由本项目使用 AI 辅助编写的 [generate_demo_luts.py](tools/generate_demo_luts.py) 脚本生成。 |
| [颗粒噪声](Resources/noise.png)、[暖色漏光](Resources/overlay_warm.png)、[冷色漏光](Resources/overlay_cool.png) | 均由 [generate_demo_textures.sh](tools/generate_demo_textures.sh) 脚本生成。 |
| [示例滤镜包](Examples/MyLook) | `look.cube` 复用内置的 `bmber.cube`，`overlay/leak_warm.png` 复用 `overlay_warm.png`。 |
| [应用图标](Resources/Assets.xcassets/AppIcon.appiconset) | 使用 OpenAI 图像生成工具为本项目生成，再适配 macOS 图标尺寸。[README 展示图](docs/images/emulsion.png) 取自 macOS 渲染的应用图标。 |
| 原型截图 `prototype-*.png` | 展示[交互原型](prototype.html)中的示例场景。场景由 `makeScene()` 使用 Canvas 绘制。 |

## 字体与外部资源

[时间水印](Sources/Render/TimestampRenderer.swift)使用程序绘制的点阵和七段字模。[照片边框](Sources/Render/FrameRenderer.swift)和交互原型使用系统提供的字体。仓库不分发字体文件。

系统框架、系统字体及用户自行导入的照片和滤镜不在本项目的 MIT 授权范围内。相关权利归各自权利人所有。
