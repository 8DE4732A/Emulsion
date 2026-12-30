# Emulsion · macOS 照片应用详细设计

> 版本：v1.0
> 日期：2026-12-29
> 目标平台：macOS 13+（Apple Silicon 优先，兼容 Intel）
> 技术路线：SwiftUI + Core Image 主链路 + Metal 编写的自定义 CIKernel
> 目标：导入照片，选择 Look，按滤镜链处理，实时预览并导出

---

## 1. 目标与范围

### 1.1 目标

1. 导入相机/手机照片：JPEG、HEIC、TIFF、PNG、RAW
2. 按 `Look` 配方应用完整效果链：LUT 调色、柔焦、暗角、颗粒、色差、叠加、边框
3. 代理分辨率实时预览，全分辨率导出，保留 EXIF/ICC
4. Look 以数据包形式管理，可扩展、可导入第三方包
5. 提供自定义预设与 LUT 烘焙能力（第二阶段）

### 1.2 非目标（v1）

- 不做实时相机预览（照片编辑优先）
- 不做美颜、瘦脸、AR 特效
- 不做视频（第二阶段）
- 不内置脚本运行时（见 3.3）

---

## 2. 总体架构

```
┌────────────────────────────────────────────────────────────┐
│ SwiftUI UI                                                 │
│  Look 列表 │ 预览画布 │ 参数面板 │ 导出                      │
└───────────────┬────────────────────────────────────────────┘
                │
┌───────────────▼────────────────────────────────────────────┐
│ RenderEngine（Core Image）                                  │
│  CIImage → 按 LookRecipe 依次应用                            │
│   LUT → CIColorCubeWithColorSpace                           │
│   精确滤镜 → CIColorKernel（Metal）                          │
│   模糊/合成 → 内置 CIFilter 或自定义 kernel                  │
│  预览：代理尺寸；导出：全尺寸                                │
└───────────────┬────────────────────────────────────────────┘
                │
┌───────────────▼────────────────────────────────────────────┐
│ KernelLibrary（Metal .ci.metal）                            │
│  vignette / grain / softfocus / aberration / blend …       │
└───────────────┬────────────────────────────────────────────┘
                │
┌───────────────▼────────────────────────────────────────────┐
│ LookPackLoader                                              │
│  look.json + LUT + noise + overlay + frame                  │
└────────────────────────────────────────────────────────────┘
```

### 2.1 目录结构

```
Emulsion/
  App/
    EmulsionApp.swift
    Document.swift
    EditorView.swift
    PreviewView.swift
    LookListView.swift
    InspectorView.swift
  Core/
    RenderEngine.swift
    LookRecipe.swift
    LookPackLoader.swift
    CubeLoader.swift
    KernelLibrary.swift
    ExportService.swift
    ColorSpacePolicy.swift
  Kernels/
    Kernels.ci.metal
  Resources/
    looks/<id>/
      look.json
      <lut>.cube
      noise.png / noise2.png
      overlay/*.png
      frame/2_3.png / 3_2.png
  Tests/
    GoldenImageTests/
    KernelTests/
```

---

## 3. 数据模型

### 3.1 Look 包格式

一个 Look 是一个目录，`look.json` 描述滤镜链与参数：

```json
{
  "schema": 1,
  "id": "bmber",
  "name": "Bmber 400",
  "version": "1.0",
  "look": [
    {"type": "lut", "file": "bmber.cube", "intensity": 1.0},
    {"type": "softfocus", "radius": 4, "widthOffset": 4.9,
     "heightOffset": 5.8, "colorMultiplier": 0.78, "maskRadius": 0.66},
    {"type": "vignette", "color": [0, 0, 0], "alpha": 0.55,
     "start": 0.32, "end": 0.68},
    {"type": "overlay", "file": "overlay/leak_01.png",
     "blend": "screen", "opacity": 1.0, "pick": "random"},
    {"type": "grain", "noise": ["noise.png", "noise2.png"],
     "amount": 27.0, "size": 20.0}
  ],
  "frame": {
    "enabledByDefault": true,
    "mode": "asset",
    "caption": "{lookName}",
    "brand": "EMULSION",
    "matte": "#f4efe4",
    "ink": "#2f2a24",
    "innerShadow": true,
    "aspects": {
      "2:3": {"assets": ["frame/2_3.png"], "pick": "fixed"},
      "3:2": {"assets": ["frame/3_2.png"], "pick": "fixed"},
      "1:1": {"assets": ["frame/1_1_a.png", "frame/1_1_b.png"], "pick": "random"}
    }
  }
}
```

支持的滤镜类型：

| type | 参数 | 说明 |
|---|---|---|
| `lut` | `file`, `intensity` | 3D LUT（64³） |
| `softfocus` | `radius`, `widthOffset`, `heightOffset`, `colorMultiplier`, `maskRadius` | 高光扩散 |
| `vignette` | `color`, `alpha`, `start`, `end` | 径向压暗 |
| `overlay` | `file`, `blend`, `opacity`, `pick` | 漏光/灰尘叠加 |
| `grain` | `noise`, `amount`, `size` | 胶片颗粒 |
| `aberration` | `blur`, `falloff` | 径向色差 |
| `levels` | `min`, `mid`, `max`, `minOut`, `maxOut` | 色阶 |
| `whiteBalance` | `temperature`, `tint` | 白平衡 |
| `unsharp` | `intensity`, `radius` | 锐化 |
| `exposure` | `ev` | 曝光 |
| `saturation` | `value` | 饱和度 |

### 3.2 编辑状态（非破坏）

```json
{
  "source": "IMG_0001.HEIC",
  "lookID": "bmber",
  "adjust": {
    "lookIntensity": 1.0,
    "grainAmount": 0.8,
    "vignetteAlpha": 1.0
  },
  "frameEnabled": true
}
```

sidecar 文件 `<photo>.emulsion` 保存，随时重渲染，不修改原图。

### 3.3 扩展模型：为什么不用脚本运行时

本设计采用 **数据驱动配方 + 固定滤镜库**：

```
look.json（纯数据） + 固定滤镜库（Swift / Core Image / Metal）
```

不嵌入 Lua/JS 运行时，理由：

| 维度 | 脚本方案 | 本设计 |
|---|---|---|
| 下发内容 | 可执行代码 | 纯数据 |
| 安全 | 需要沙箱、审计 | 只引用已知滤镜 |
| 性能 | 脚本→引擎绑定开销 | CI/Metal 直达 |
| 调试 | 脚本 + shader 双层 | Swift + Metal 单栈 |
| 维护 | 维护 VM/绑定/加密 | 无运行时 |

新增 Look：写 JSON + 素材，不改代码。
新增滤镜类型：发版，或下发**签名 kernel 包**（预编译 `.metallib` + 固定入口，App 只加载白名单函数）。

后续扩展备选：

1. **Kernel Registry + 签名资源包**（推荐）
2. 参数表达式（安全求值，不引入完整语言）
3. JavaScriptCore 只做参数计算（不碰渲染）
4. 完整脚本运行时（仅当建立第三方作者生态时）

---

## 4. 渲染管线

### 4.1 输入

```swift
func loadImage(_ url: URL) -> CIImage? {
    guard let img = CIImage(contentsOf: url,
                            options: [.applyOrientationProperty: true]) else { return nil }
    return ColorSpacePolicy.standardize(img)
}
```

- RAW：`CIRAWFilter(imageURL:)`
- HEIC/JPEG：`CIImage(contentsOf:options:)`
- 方向、ICC 在入口统一处理

### 4.2 执行流程

```
CIImage(input)
  → filter 1 → filter 2 → ... → frame
  → 预览：createCGImage（代理尺寸）
  → 导出：writeJPEG/HEIFRepresentation（全尺寸）
```

### 4.3 双分辨率

| 用途 | 长边 | 目标 |
|---|---|---|
| Look 缩略图 | 240 px | 缓存 |
| 预览 | 屏幕尺寸（~2048） | 参数变化 < 50 ms |
| 导出 | 原始分辨率 | 显示进度 |

预览与导出共用同一份 `LookRecipe`，只改渲染尺寸。

---

## 5. 色彩管理

### 5.1 工作空间

胶片 LUT、颗粒、暗角公式都基于 **sRGB 编码值**。Core Image 默认工作空间是线性的，混用会导致 LUT 偏色、颗粒对比异常。

首版：

```swift
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CIContext(options: [
    .workingColorSpace: sRGB,
    .outputColorSpace: sRGB,
    .cacheIntermediates: true
])
```

- 工作空间设为 sRGB（非线性），kernel 直接按公式运算
- 广色域输入（Display P3）：先在入口转换到 sRGB
- HDR/EDR 不在 v1 范围；后续迁移到线性空间并重新生成 LUT

### 5.2 Alpha

Core Image 使用预乘 alpha。v1 只处理不透明照片：

- kernel 输入/输出均按预乘处理
- 叠加图/边框交给 CI 合成滤镜
- 若输入带透明通道：入口 `unpremultiply()`、出口 `premultiply()`，或先合成到不透明背景

---

## 6. 滤镜规格

### 6.1 LUT

**实现**：`CIColorCubeWithColorSpace`（macOS 10.15+）

- `cubeDimension = 64`
- `cubeData`：64³ × RGBA float32，R 最快，alpha=1
- `colorSpace = sRGB`
- 强度：`CIDissolveTransition`（`inputTime = intensity`）

```swift
func applyLUT(_ image: CIImage, cube: Data, intensity: Float) -> CIImage {
    let lut = CIFilter.colorCubeWithColorSpace()
    lut.inputImage = image
    lut.cubeDimension = 64
    lut.cubeData = cube
    lut.colorSpace = CGColorSpace(name: CGColorSpace.sRGB)

    let mix = CIFilter.dissolveTransition()
    mix.inputImage = image
    mix.targetImage = lut.outputImage
    mix.inputTime = intensity
    return mix.outputImage!
}
```

**数据**：优先读取 `.cube`；也支持运行时解码 512×512 PNG 并转换为 cube。
**缓存**：64³ float32 约 4 MB/Look，LRU 缓存 3–5 个。

### 6.2 暗角（CIColorKernel）

公式：

```glsl
d = distance(uv, vec2(0.5, 0.5));
percent = smoothstep(start, end, d);
out = mix(src, color, percent * alpha);
```

```metal
#include <metal_stdlib>
#include <CoreImage/CoreImage.h>
using namespace metal;

extern "C" { namespace coreimage {

float4 vignette(__sample src, float4 color, float alpha,
                float start, float end, float2 size) {
    float2 uv = destCoord() / size;
    float d = distance(uv, float2(0.5));
    float t = clamp((d - start) / (end - start), 0.0, 1.0);
    float p = t * t * (3.0 - 2.0 * t) * alpha;
    return mix(src, color, p);
}

}}
```

调用：

```swift
let out = kernel.apply(extent: image.extent, arguments: [
    image,
    CIVector(x: 0, y: 0, z: 0, w: 1),
    alpha, start, end,
    CIVector(x: image.extent.width, y: image.extent.height)
])
```

### 6.3 颗粒（CIColorKernel）

公式：

- 双噪声纹理按 `mul = size/100` 混合
- 平铺坐标：`uv * (ratio, 1) * 4`
- 亮度响应：`lum = smoothstep(0.75, 1.0, luminance)`
- overlay 式混合：

```glsl
c = in <= 0.5 ? 2*in*g : 1 - 2*(1-in)*(1-g);
c = 0.5*(c*g*1.75) + 0.5*c;
out = mix(in, c, amount * (1 - lum));
```

**实现**：

1. Swift 侧把 noise 图 `CIAffineTile` 成画布大小
2. kernel 用 `samplerCoord` 1:1 采样
3. 两张噪声可先在 Swift 侧按 `mul` 混合成一张

```metal
float4 grain(__sample src, sampler grainTex, float amount) {
    float g = sample(grainTex, samplerCoord(grainTex)).r;
    float lum = dot(src.rgb, float3(0.299, 0.587, 0.114));
    float lumf = smoothstep(0.75, 1.0, lum);
    float3 c;
    c.r = src.r <= 0.5 ? 2.0*src.r*g : 1.0 - 2.0*(1.0-src.r)*(1.0-g);
    c.g = src.g <= 0.5 ? 2.0*src.g*g : 1.0 - 2.0*(1.0-src.g)*(1.0-g);
    c.b = src.b <= 0.5 ? 2.0*src.b*g : 1.0 - 2.0*(1.0-src.b)*(1.0-g);
    c = 0.5*(c*g*1.75) + 0.5*c;
    float k = amount*(1.0 - lumf);
    return float4(mix(src.rgb, c, k), src.a);
}
```

**说明**：v1 省略 3×3 邻域平滑；如需完全一致，用 `samplerTransform` 做 3×3 平均。
**视频**：按帧时间慢速偏移噪声，避免闪烁。

### 6.4 柔焦

结构：

1. 半分辨率两遍可分离高斯（9 taps，权重 `exp(-pos²/(0.5r²))`）
2. 合成：

```glsl
r = clamp(distance(uv,0.5) / maskRadius, 0, 1);  // maskRadius==0 时 r=1
c = 1 - (1-in)*(1-blur*0.75);
c = c*blur*1.5 + c*c*(1-blur*1.5);
c *= colorMultiplier;
out = mix(in, c, r);
```

```metal
float4 softfocusComposite(__sample src, __sample blur, float2 size,
                          float mul, float radius) {
    float2 uv = destCoord() / size;
    float r = (radius <= 0.0) ? 1.0 :
              clamp(distance(uv, float2(0.5)) / radius, 0.0, 1.0);
    float3 c = 1.0 - (1.0 - src.rgb) * (1.0 - blur.rgb * 0.75);
    c = c * blur.rgb * 1.5 + c * c * (1.0 - blur.rgb * 1.5);
    c *= mul;
    return float4(mix(src.rgb, c, r), src.a);
}
```

快速版：`CIGaussianBlur` 近似；精确版：自定义 1D blur kernel（水平/垂直各一次）。

### 6.5 色差（CIColorKernel）

```metal
float4 aberration(__sample src, float2 size, float strength, float falloff) {
    float2 uv = destCoord() / size;
    float2 d = uv - 0.5;
    float k = strength * falloff * 0.05;
    float2 off = d * k * size;
    float r = sample(src, samplerTransform(src, destCoord() + off)).r;
    float g = src.g;
    float b = sample(src, samplerTransform(src, destCoord() - off)).b;
    return float4(r, g, b, src.a);
}
```

### 6.6 叠加 / 漏光

- 多张 RGBA PNG，按画布缩放
- 混合模式：Normal / Multiply / Screen / Overlay / SoftLight / HardLight / Difference / ColorDodge / ColorBurn / LinearDodge
- 优先用 CI 内置混合滤镜 + `CISourceOverCompositing`
- `opacity` 用 `CIDissolveTransition`
- `pick: random` 时按拍摄序号/随机数选图，并在 sidecar 记录选择

### 6.7 其它滤镜

| 滤镜 | 实现 |
|---|---|
| 曝光 | `CIExposureAdjust` |
| 饱和度 | `CIColorControls.saturation` |
| 对比度 | `(x-0.5)*k+0.5` |
| 色阶 | 自定义 kernel（min/mid/max + gamma + output range） |
| 白平衡 | `CITemperatureAndTint` |
| 锐化 | `CIUnsharpMask` |
| 曲线 | `CIToneCurve` |

### 6.8 边框

边框是 **Look 预设的一部分**，不是一个全局开关；不同 Look 可以有完全不同的边框（纸张、黑边、无边框、随机多款）。

**字段**

| 字段 | 说明 |
|---|---|
| `enabledByDefault` | 选中该 Look 时边框默认是否开启（用户仍可在 UI 里关掉） |
| `mode` | `asset`（PNG 素材）/ `procedural`（程序生成纯色纸边 + 文字）/ `none` |
| `caption` | 边框文字模板，支持 `{lookName}`、`{iso}`、`{date}`、`{frameNo}` |
| `brand` | 右下角品牌文字，可留空 |
| `matte` / `ink` | 程序生成时的纸色与文字色 |
| `innerShadow` | 是否绘制内阴影（照片窗口的“嵌入感”） |
| `aspects` | 按输出比例（2:3 / 3:2 / 1:1…）分别指定素材列表与选择策略 |
| `pick` | `fixed`（固定第一张）/ `random`（随机）/ `sequence`（按拍摄序号轮换） |

**行为**

1. 照片先按目标比例（由 Look 的 `frame.aspects` 决定）裁剪
2. 跑完所有滤镜后，按比例选择一张边框素材（或程序生成）
3. 边框按画布尺寸缩放，`composited(over:)` 做 Normal alpha 叠加
4. 透明窗口露出照片；不透明部分覆盖边缘
5. 随机/序列选择结果写入 sidecar，导出与预览保持一致
6. 用户关闭边框时直接跳过该阶段

**两种实现**

- **素材边框**：带透明窗口的 RGBA PNG；设计自由度最高（纸张纹理、手写体、胶卷边码、齿孔等）
- **程序边框**：由 `matte/ink/caption/brand/innerShadow` 生成；适合没有设计素材的第三方 Look，文件更小

**与滤镜链的关系**：边框永远在最后一步（时间戳贴纸之前），不参与 LUT/颗粒/暗角计算；边框自身的纸张颗粒属于素材，不额外加全局颗粒。

### 6.9 降级

| 能力 | v1 |
|---|---|
| 美颜/瘦脸 | 不实现，UI 标注 |
| 复杂混合模式 | 用常用 CI 混合滤镜覆盖 |
| 自定义 shader 包 | 第二阶段（签名 kernel 包） |

---

## 7. Metal CIKernel 工程细节

### 7.1 编译

- `Kernels.ci.metal` → Build Settings 的 Other Metal Compiler Flags 设为 `-fcikernel`
- 读取 `default.metallib` 的 Data：

```swift
let data = try Data(contentsOf: Bundle.main.url(forResource: "default",
                                                withExtension: "metallib")!)
let kernel = CIColorKernel(functionName: "vignette", fromMetalLibraryData: data)
```

- 最低 macOS 10.14；`CIColorCubeWithColorSpace` 需要 10.15
- 旧系统降级：CIKL 字符串 kernel 或跳过

### 7.2 坐标与采样

- `destCoord()`：当前像素的全局坐标（CI 分块时仍为全局）
- `__sample`：在当前像素处采样输入
- 偏移采样：`sample(img, samplerTransform(img, destCoord() + offset))`
- 噪声优先预平铺成画布，kernel 内 `samplerCoord` 1:1 采样

### 7.3 精度

- 中间纹理 `.rgba16Float`
- 工作空间 sRGB 时，kernel 输入为 0–1 的 sRGB 编码值
- 全链路预乘 alpha，除混合外不要反复反预乘

### 7.4 错误处理

- kernel 加载失败 → 记录日志，滤镜降级跳过，UI 标注
- 参数越界 → Swift 侧 clamp
- 导出失败 → 回退分块渲染

---

## 8. UI/UX

```
┌──────────────────────────────────────────────────────────────┐
│ 工具栏：打开 / 前后对比 / 导出 / 缩放                         │
├──────────┬───────────────────────────────────┬───────────────┤
│ Look 列表 │          预览画布                  │ 参数面板       │
│ 缩略图    │                                   │ LUT 强度       │
│ 搜索      │                                   │ 颗粒强度       │
│          │                                   │ 暗角强度       │
│          │                                   │ 边框开关       │
├──────────┴───────────────────────────────────┴───────────────┤
│ 状态栏：分辨率 / 色彩空间 / 渲染耗时                          │
└──────────────────────────────────────────────────────────────┘
```

- 拖拽/文件菜单/最近打开
- 画幅比例：原始 / 2:3 / 3:2 / 1:1；切换时按中心裁剪，边框按比例选择素材
- 按住空格或在工具栏切换前后对比
- 参数变化只重渲染代理，不阻塞 UI
- 导出：JPEG/HEIC/TIFF、质量、色彩空间、是否保留 EXIF
- 批量：选中多张 → 同一 Look → 后台队列

**交互原型**：

- `prototype.html`：单文件，浏览器打开即可；支持打开/拖入图片、切换 Look、画幅比例、参数、边框、前后对比、导出 PNG
- `prototype-frames.png`：两种 Look 边框（暖白纸边 / 黑卡纸边）在 2:3 画幅下的对比
- 原型中的处理为近似模拟，不代表最终渲染质量

---

## 9. 导入 / 导出

### 9.1 导入

```swift
let opts: [CIImageOption: Any] = [.applyOrientationProperty: true]
var image = CIImage(contentsOf: url, options: opts)
if isRAW(url) { image = CIRAWFilter(imageURL: url)?.outputImage }
```

- 保留原始 EXIF；编辑状态写 sidecar
- 沙盒：security-scoped bookmark

### 9.2 导出

```swift
try ctx.writeHEIFRepresentation(of: image,
                                to: url,
                                format: .RGBA8,
                                colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                                options: [:])
```

- JPEG 质量 0.8–1.0；TIFF 可选 16-bit
- 写回 EXIF；GPS 默认移除
- 批量：`TaskGroup` 限并发（建议 2）

---

## 10. 视频（第二阶段）

- 播放/导出：`AVVideoComposition(asset:applyingCIFiltersWithHandler:)`
- 每帧 `sourceImage` → 同一 `RenderEngine` → `finish`
- 颗粒按 `compositionTime` 慢速偏移
- 视频色彩（BT.709 limited range）在入口转换到 sRGB full range
- 目标：1080p30 < 20 ms/帧；4K 不足时再考虑 Metal 全链路

---

## 11. 测试与验收

### 11.1 Golden Image

- 测试图：色卡、肤色、风景、夜景、黑白、渐变
- LUT 阶段：与参考工具（Resolve/ffmpeg）输出逐像素比对
- kernel 阶段：容差 ±2/255；颗粒比较统计量
- XCTest 输出最大误差与差异图

### 11.2 性能目标

| 场景 | 目标 |
|---|---|
| 代理预览（2048 长边）调参 | < 50 ms |
| 24MP 导出（LUT + 5 滤镜） | < 1.5 s |
| 批量 100 张 | 稳定，内存 < 2 GB |

### 11.3 兼容性

- macOS 13/14/15
- Apple Silicon + Intel 各测
- Display P3、HEIC、RAW 抽样

---

## 12. 里程碑

| 阶段 | 内容 | 预估 |
|---|---|---|
| M0 | 工程骨架、打开/预览/导出、LUT | 2–3 天 |
| M1 | 暗角、颗粒 kernel + 配方加载 | 3–5 天 |
| M2 | 柔焦、色差、叠加、边框 | 4–6 天 |
| M3 | 参数面板、前后对比、批量 | 3–4 天 |
| M4 | Golden 测试、性能、签名/公证 | 3–5 天 |
| M5（可选） | 视频导出 | 1–2 周 |

---

## 13. 风险与对策

| 风险 | 影响 | 对策 |
|---|---|---|
| 色彩空间不一致 | 偏色 | 固定 sRGB 工作空间；LUT 逐像素回归 |
| CIKernel 坐标语义 | 暗角/颗粒位置错 | 渐变图先验证；噪声预平铺 |
| 大图内存 | 导出崩溃 | CI 自动分块；限并发；必要时 8-bit |
| 性能不达标 | 预览卡顿 | 代理分辨率、半分辨率模糊、缓存 |
| 素材版权 | 无法分发 | 只用自建/授权 LUT、边框、噪声 |
| 旧系统不支持 | 用户受限 | 最低 10.15；旧系统降级 kernel |

---

## 14. 附录：公式与参数范围

| 滤镜 | 参数 | 典型范围 |
|---|---|---|
| LUT | intensity | 0–1 |
| 暗角 | color, alpha, start, end | alpha 0–1；start/end 0–1 |
| 颗粒 | amount, size | 0–100 |
| 柔焦 | radius, widthOffset, heightOffset, colorMultiplier, maskRadius | radius 1–15；offset 0–10 |
| 色差 | blur, falloff | 0–1；1–10 |
| 叠加 | blend, opacity | opacity 0–1 |
| 曝光 | ev | -10–10 |
| 饱和度 | value | 0–2 |
| 色阶 | min/mid/max/minOut/maxOut | 0–1；mid 0.01–9.99 |
| 白平衡 | temperature, tint | 4000–7000 K；-200–200 |

示例 Look 的完整参数见 `Resources/looks/bmber/look.json`。

---

## 15. 验收清单

- [ ] 打开 JPEG/HEIC/RAW，方向正确
- [ ] Look 可切换，代理预览 < 50 ms
- [ ] LUT 与参考输出一致
- [ ] 暗角/颗粒/柔焦/色差在容差内
- [ ] 边框按方向自动选择，透明窗口正确
- [ ] 全分辨率导出，EXIF/ICC 正确
- [ ] 批量 50 张稳定
- [ ] 参数变化不阻塞 UI
- [ ] Golden 测试通过
