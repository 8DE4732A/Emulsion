# Resources

本目录包含内置 Look 的清单、示例 LUT 与示例纹理。除 `looks.json` 外，二进制示例素材都由仓库内脚本生成，便于复现与审计。

## 文件说明

| 文件 | 说明 | 来源 |
| --- | --- | --- |
| `looks.json` | 内置 Look 定义与参数 | 手工维护 |
| `bmber.cube` | Bmber 400 的 33³ LUT | `tools/generate_demo_luts.py` |
| `werdant.cube` | Werdant 200 的 33³ LUT | `tools/generate_demo_luts.py` |
| `mocturne.cube` | Mocturne 800 的 33³ LUT | `tools/generate_demo_luts.py` |
| `sierra.cube` | Sierra 100 的 33³ LUT | `tools/generate_demo_luts.py` |
| `mono.cube` | Monochrome 400 的 33³ LUT | `tools/generate_demo_luts.py` |
| `sunbleach.cube` | Sunbleach 200 的 33³ LUT | `tools/generate_demo_luts.py` |
| `overlay_warm.png` | 1200×800 暖色漏光 | `tools/generate_demo_textures.sh` |
| `overlay_cool.png` | 1200×800 冷色漏光 | `tools/generate_demo_textures.sh` |
| `noise.png` | 1024×1024 8-bit 灰度颗粒 | `tools/generate_demo_textures.sh` |
| `default.metallib` | 构建时由 `Kernels/Kernels.ci.metal` 编译 | Xcode pre-build script；已加入 `.gitignore` |

## 重新生成 LUT

```bash
python3 tools/generate_demo_luts.py
```

脚本中的 `LOOKS` 保存每个示例 Look 的调色参数，`grade()` 对 33×33×33 RGB 网格逐点计算，输出标准 `.cube`。这些 LUT 是解析式生成的演示观感，**不是真实胶片的测量数据，也不是第三方 LUT 的拷贝**。

脚本只写 `Resources/*.cube`，不会覆盖 `looks.json`。修改参数后，如需改名或调整 UI 元数据，请同步编辑 `looks.json`。

## 重新生成纹理

需要 `ffmpeg`：

```bash
./tools/generate_demo_textures.sh
# 或输出到指定目录：
./tools/generate_demo_textures.sh /tmp/emulsion-textures
```

- `overlay_warm.png`：黑底 + 右上角高斯光斑，中心 `(1000, 150)`，sigma `260`，颜色 `(255, 150, 70)`。
- `overlay_cool.png`：黑底 + 左上角高斯光斑，中心 `(180, 160)`，sigma `240`，颜色 `(90, 170, 255)`。
- `noise.png`：`ffmpeg` 随机灰度噪声，`alls=90`。因为使用随机噪声，重新生成会得到不同图案。

## 示例 Look

`Examples/MyLook` 中的 `look.cube` 是 `bmber.cube` 的副本，`overlay/leak_warm.png` 是 `overlay_warm.png` 的副本，仅用于演示自定义 Look 包格式。

## 授权

项目代码、文档与上表中的项目素材按根目录 [MIT LICENSE](../LICENSE) 授权。第三方与素材来源说明见 [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md)。
