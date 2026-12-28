# Godot PCVR 实验室起步工程

用一套 Godot 工程同时支持 Windows 桌面预演和 PICO 串流。仓库把[《晶面之间》](https://github.com/3513309237/bragg-lab-pcvr)项目中实际用过的 OpenXR 配置、操作习惯、教学节奏、测试与 Windows 发布流程，整理成一个能直接运行的小实验。

**第一次建议先跑桌面版。** 装入滑块，合上护罩，阅读右板后点「开始播放」。金色虚线表示平衡位置。滑块运行 5 秒后停在左端。可以重播，也可以点「继续」，打开护罩、归还滑块并导出 JSON。

| 目标 | 从哪里开始 |
|---|---|
| 跑通桌面版 | [准备环境和运行](#准备环境和运行) |
| 连接 PICO、检查映射或处理没有手柄的问题 | [Windows 与 PICO 设置](docs/setup.md) |
| 改成自己的项目 | [替换模型、公式、教学和操作](docs/new-project.md) |
| 进行回归、导出和发布 | [从原型到发布](docs/workflow.md) |
| 自动构建并发布 Windows ZIP | [GitHub 发布指南](docs/GitHub发布.md) |
| 戴上头显前做准备 | [试戴记录表](docs/wear-test.md) |

## 准备环境和运行

使用 Windows 10 / 11 x64、支持 Vulkan 的显卡、[Godot 4.7.2 标准版](https://godotengine.org/download/archive/)和 [PowerShell 7](https://learn.microsoft.com/zh-cn/powershell/scripting/install/installing-powershell-on-windows)。本例用系统中文字体。基础预演无需头显、Blender、Python 或任何 Godot 插件。

完整解压或克隆仓库，在根目录打开 PowerShell 7。将第一行改为自己的编辑器路径。命令行推荐使用文件名以 `_console.exe` 结尾的版本。

```powershell
$env:GODOT_EXE = 'D:\Tools\Godot\Godot_v4.7.2-stable_win64_console.exe'
./tools/lab.ps1 test
./tools/lab.ps1 desktop
```

也可以用 Godot 项目管理器导入 [lab/project.godot](lab/project.godot)。若电脑安装了 OpenXR 运行时，建议使用上面的桌面命令明确关闭 XR。

| 操作 | 桌面 | PICO |
|---|---|---|
| 按右板按钮 | 鼠标左键 | 右手指向后扣扳机 |
| 移动模型 | 按住模型区拖动 | 左扳机按住模型区拖动 |
| 缩放模型 | 滚轮 | 右摇杆前后 |
| 复位模型 | Home | 右手 B |
| 重新确定正前方 | 固定桌面视角 | 左手 Y，平视前方 |
| 暂停、重播 | 右板按钮 | 右板按钮 |

## 一个脚本，六个入口

```powershell
./tools/lab.ps1 editor    # 打开项目编辑器
./tools/lab.ps1 desktop   # 桌面预演，XR 关闭
./tools/lab.ps1 pico      # 串流就绪后接入 OpenXR
./tools/lab.ps1 test      # 导入、状态与交互测试、主场景复测
./tools/lab.ps1 capture   # 使用本机显卡生成 3 张桌面图、3 对模拟双眼图
./tools/lab.ps1 build     # 复制干净工程、回归、导出 Windows、解压运行、生成校验值
```

`build` 需要在同一 Godot 编辑器中安装匹配的 **4.7.2.stable Windows x86_64 导出模板**。每次命令的结果保存在独立的 `out/<时间与编号>/` 目录。生成的 ZIP 完整解压后双击 `Desktop.cmd` 或 `PICO.cmd`。报告由体验者主动导出，默认保存在 `%APPDATA%\PCVRLabStarter_v1\reports`。

## 可以带到下一个项目的部分

- [工程设置](lab/project.godot)、[手柄动作映射](lab/openxr_action_map.tres)与 [Windows 导出预设](lab/export_presets.cfg)。
- [输入与空间定位](lab/core/interaction.gd)负责从同一张面板解析鼠标和手柄射线，过滤扳机抖动，限制拖动与缩放。
- [教学状态与联锁](lab/core/session.gd)负责装入、闭合、预读、播放、暂停、定格、归还和报告。先改 [示例公式和讲解](lab/example/lesson.gd)与 [三维模型](lab/example/apparatus.gd)，即可开始新课题。
- [自动化测试](tests/check.gd)与 [双眼截图](tests/capture.gd)保留真实渲染和模拟输入的区别。组装、开罩与归还通过按钮演示，若需要六自由度器件抓取，请按新课题补充器件约束与回归用例。

## 验证范围

本例使用 Godot 4.7.2、Windows x64 和 PowerShell 7 实测，593 项自动化断言通过，生成了 9 张显卡渲染图。打包后的 Windows 程序在独立解压目录中完成了主场景自动回放。校准、手柄追踪、串流延迟和佩戴舒适度仍需在实际头显中确认。

[Godot-LICENSE.txt](docs/Godot-LICENSE.txt) 随 Windows 成品分发，记录引擎和所含第三方依赖的许可。该文件仅适用于对应依赖。仓库未附带编辑器、导出模板、串流安装包、个人记录或任何账户配置。
