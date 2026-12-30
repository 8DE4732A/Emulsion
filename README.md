<p align="center">
  <img src="docs/images/emulsion.png" alt="Emulsion 胶片落日图标" width="320" height="320">
</p>

<h1 align="center">Emulsion</h1>

<p align="center">macOS 胶片风格照片编辑器。</p>

本项目是独立开源项目，示例 Look 名称均为自创，与任何胶片或软件厂商无关。

SwiftUI + Core Image 主链路，暗角与颗粒使用 Metal 编写的 CIKernel。

## 环境

- macOS 13+
- Xcode 27+
- 首次编译 Metal CIKernel 需要下载工具链：

```bash
xcodebuild -downloadComponent MetalToolchain
```

## 生成与构建

```bash
# 生成 Xcode 工程（需要 xcodegen: brew install xcodegen）
xcodegen generate

# 命令行构建
xcodebuild -project Emulsion.xcodeproj \
  -scheme Emulsion \
  -configuration Debug \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO build

# 启动
open build/Build/Products/Debug/Emulsion.app
```

也可以直接用 Xcode 打开 `Emulsion.xcodeproj`，选择 Emulsion scheme 运行。

## 发布

推送 `v*` 标签会触发 `.github/workflows/release.yml`：

```bash
git tag v0.1.0
git push origin v0.1.0
```

GitHub Actions 会构建 Release、做 ad-hoc 签名，并上传 `Emulsion-<version>.zip`、`Emulsion-<version>.dmg` 和 `SHA256SUMS.txt` 到对应 Release。该构建未做 Developer ID 签名和公证，首次打开需要在 Finder 中右键 App 选择「打开」。

## 无界面渲染（用于验证）

```bash
./build/Build/Products/Debug/Emulsion.app/Contents/MacOS/Emulsion \
  --render <图片路径> <lookID> <输出.png>
```

示例：

```bash
./build/Build/Products/Debug/Emulsion.app/Contents/MacOS/Emulsion \
  --render ~/Pictures/photo.jpg bmber /tmp/out.png
```

## 当前功能

- 打开 JPEG / HEIC / PNG / TIFF / RAW（ImageIO / CIImage）
- 6 款示例 Look（Bmber 400、Werdant 200、Mocturne 800、Sierra 100、Monochrome 400、Sunbleach 200）
- LUT 调色（`.cube`）
- 暗角（Metal CIKernel）
- 柔焦（半分辨率高斯 + Metal 合成 kernel）
- 色差（Metal CIKernel，径向 RGB 偏移）
- 漏光叠加（Screen 混合 + 内置光晕素材）
- 颗粒（Metal CIKernel + 静态噪声纹理）
- 画幅比例：原始 / 2:3 / 3:2 / 1:1（中心裁剪）
- **专业模式**：完整流水线（LUT → 柔焦 → 色差 → 暗角 → 漏光 → 颗粒 → 时间水印 → 边框），每一步可开关、参数可调
- **时间水印**：读取 EXIF 拍摄时间；样式可选 **点阵 LED（自绘）/ 数码管（自绘）**；日期/日期+时间、右下/左下/右上、橙/白/红、大小、透明度
- **单步预览**：选择「预览到」某一步，查看该步骤之后的结果
- 简单模式：Look 强度、颗粒、暗角、柔焦、色差、漏光叠加的总强度滑杆
- 素材边框（PNG 透明窗口）+ 多边框变体（「换边框」按钮）
- 前后对比滑杆（拖动分隔线）
- 导出 PNG / JPEG / HEIC，可调质量，保留 EXIF 与 sRGB ICC
- 批量导出（多选照片 → 输出文件夹）
- 导入 `.cube` 或完整 Look 文件夹；侧边栏管理、删除导入的 Look
- 程序化纸张边框（颜色、文字、内阴影由 Look 预设定义）
- 代理预览（长边 2048）与全分辨率 PNG 导出
- `--render` 命令行渲染

## 自定义 Look 包格式

支持两种导入方式：

1. **直接导入 `.cube`**：创建一个只有 LUT 的 Look（名称取文件名）
2. **导入文件夹**：`look.json` + LUT + 可选资源

```
MyLook/
  look.json          # 必需
  look.cube          # 必需（当前仅支持 .cube；PNG LUT 待实现）
  overlay/leak.png   # 可选：漏光/叠加图
  noise.png          # 可选：自定义颗粒噪声
```

`look.json` 示例：

```json
{
  "id": "my-look",
  "name": "My Look",
  "subtitle": "我的胶片",
  "lut": "look.cube",
  "lutIntensity": 1.0,
  "vignetteAlpha": 0.35,
  "vignetteStart": 0.3,
  "vignetteEnd": 0.9,
  "grainAmount": 0.25,
  "softFocus": {
    "radius": 4,
    "widthOffset": 4.9,
    "heightOffset": 5.8,
    "colorMultiplier": 0.85,
    "maskRadius": 0.7
  },
  "aberration": { "blur": 0.02, "falloff": 3.0 },
  "overlay": { "file": "overlay/leak.png", "blend": "screen", "opacity": 0.5 },
  "frame": {
    "enabledByDefault": true,
    "mode": "procedural",
    "caption": "{lookName}",
    "brand": "EMULSION",
    "matte": "#F7F3EA",
    "ink": "#2F2A24",
    "innerShadow": true
  },
  "swatch": ["#D8A25C", "#2B2B31"]
}
```

- `id` 在导入时会重新生成，避免冲突
- `lut` / `overlay` 等路径必须是**包内相对路径**
- 可选字段省略即表示不启用
- 资源复制到 `~/Library/Application Support/Emulsion/Looks/<custom-id>/`
- 侧边栏「导入」分组里可以删除自定义 Look（右键或属性面板按钮）

## 命令行

```bash
Emulsion --list-looks
Emulsion --import-cube path/to/look.cube "My Look"
Emulsion --import-cubes path/to/cube-folder
Emulsion --import-look path/to/MyLook
Emulsion --delete-look custom-xxxxxxxx
Emulsion --import-looks path/to/lookset
Emulsion --render photo.jpg custom-xxxxxxxx out.png
Emulsion --render photo.jpg bmber out.jpg --format jpeg --quality 0.9
Emulsion --render photo.jpg bmber out.heic --format heic --quality 0.85
Emulsion --render photo.jpg bmber out.png --timestamp --timestamp-format datetime
```

## 已知限制

- 目前只支持 `.cube` LUT；PNG LUT 解析待实现
- 漏光叠加的不透明度上限为 0.9（Core Image 在 1.0 + 颗粒组合时存在崩溃问题）
- 颗粒/柔焦/色差为近似实现，优先保证观感与性能

## 待实现

- PNG LUT 解析与自定义 Look 烘焙
- 视频
- 更精确的模糊/颗粒实现（自定义 kernel 替换 CIGaussianBlur 近似）

## 自绘时间水印字模

`点阵 LED（自绘）` 和 `数码管（自绘）` 由 `TimestampRenderer` 绘制，不依赖字体文件。

- 5×7 点阵：轻微斜体、逐点亮度抖动、辉光、LED 热核心
- 七段：矢量分段，缩放更锐利

## 资源

- `Resources/looks.json`：Look 定义
- `Resources/*.cube`：示例 LUT
- `Resources/README.md`：示例素材来源与再生成方法
- `tools/generate_demo_luts.py`：重新生成示例 LUT
- `tools/generate_demo_textures.sh`：重新生成漏光与颗粒纹理
- `Kernels/Kernels.ci.metal`：CIKernel 源码
- `Resources/default.metallib`：构建时生成（`preBuildScript`）
- `prototype.html`：交互原型（浏览器打开）
- `MACAPP_DESIGN.md`：详细设计文档
- `THIRD_PARTY_NOTICES.md`：第三方与素材来源声明

## 许可证与素材来源

Emulsion 采用 [MIT 许可证](LICENSE)，允许使用、修改、分发和商用。分发本软件的副本或实质性部分时，请保留原版权声明和许可声明。

内置的 6 款 LUT 由 AI 辅助编写的脚本生成。各项素材的来源与授权范围见[素材来源与第三方声明](THIRD_PARTY_NOTICES.md)。
