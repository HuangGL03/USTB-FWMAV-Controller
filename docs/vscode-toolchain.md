# USTB FWMAV Controller · VS Code 工具链与插件

[项目首页](../README.md) · [调试与 Watch](vscode-stm32.md) · [自动安装脚本](../tools/setup-windows.ps1) · [扩展清单](../.vscode/extensions.json)

本文对应 **Windows x64、STM32H743VIH6、ST-Link/SWD**。首次安装可以全程不接板。只做交叉编译时可以跳过 VS Code 和探头驱动。工具链、调试器和环境脚本的版本以仓库内文件为准。

## 1. 首次安装

### 准备电脑

- 安装 [Git for Windows](https://git-scm.com/download/win) 和 [VS Code](https://code.visualstudio.com/download)。安装 VS Code 时启用加入 PATH，安装后重新打开终端。
- 建议使用 [PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows)。脚本使用 `curl.exe`、`tar.exe` 和 `Get-FileHash` 下载、解压和校验。Windows 10/11 的近期版本通常自带前两个命令。
- 仓库为私有时使用有读取权限的 GitHub 账号完成 Git 登录。首次准备工具包需访问 Arm、GitHub、Keil 和 VS Code Marketplace。预留数 GB 磁盘空间用于压缩包、解压目录、索引和两套构建产物。
- 使用简短且有写权限的工程路径。从包含 `CMakeLists.txt` 的根目录打开工作区。工程已在包含空格的 Windows 路径验证。

```powershell
Get-Command git, code.cmd, curl.exe, tar.exe, Get-FileHash
git clone https://github.com/HuangGL03/USTB-FWMAV-Controller.git
Set-Location .\USTB-FWMAV-Controller
& .\tools\setup-windows.ps1
```

如果已克隆，只需在工程根目录运行最后一条命令。运行前可直接审阅[安装脚本](../tools/setup-windows.ps1)。脚本按顺序完成以下操作。

1. 检查各工具的标记文件，已安装的工具会跳过。其余工具使用缓存或下载压缩包，按脚本中的 SHA-256 校验后解压到 `.tools/`。
2. 执行 Debug 配置与构建，生成固件及 `build/Debug/compile_commands.json`。
3. 调用 `code.cmd --profile STM32` 打开工程并创建或复用配置文件，安装缺少的扩展，再检查安装结果。

脚本不会烧录主控，也不会安装 Windows USB 驱动。工具路径只对本工程生效。以后从仓库根目录运行 `code --profile STM32 .` 即可。检查窗口标题中的 `STM32`，如果扩展刚安装完但尚未加载，在命令面板运行 **Developer: Reload Window**。

### 离线缓存与只编译

```powershell
& .\tools\setup-windows.ps1 -SkipEditor
```

`-SkipEditor` 会安装本地工具并构建 Debug，跳过打开编辑器和扩展安装。默认缓存位于 `.tools/packages/`。换电脑时可将这六个**保留原文件名**的包复制到另一台电脑的同一目录，或传入已有缓存的绝对路径。

```powershell
& .\tools\setup-windows.ps1 -PackageDir 'D:\STM32-Packages' -SkipEditor
```

只有缓存完整时才能离线准备工具链。离线安装 VS Code 扩展还需从受信来源准备对应的 VSIX 和依赖，在 **STM32** 配置文件的扩展面板选择“从 VSIX 安装”。缓存校验失败时，先核对文件版本并重新获取原包。已有的工具目录通过标记文件判断，若需修复部分解压的工具，先关闭占用它的进程，将对应子目录改名留作备份，再运行脚本。

## 2. 工具链与设备包

下表列出脚本实际下载的文件。手工安装时，优先把原始包放入缓存，让脚本统一处理压缩包内的目录层级。若自行解压，逐项核对最后一列的相对路径，尤其注意额外的版本号目录。

| 工具 | 固定版本与用途 | 缓存文件 | 工程内检查位置 |
| --- | --- | --- | --- |
| [Arm GNU Toolchain](https://developer.arm.com/downloads/-/arm-gnu-toolchain-downloads) | 14.3.Rel1，含 GCC、GDB、binutils、newlib-nano | `arm-gnu-toolchain-14.3.rel1-mingw-w64-x86_64-arm-none-eabi.zip` | `.tools/arm/bin/arm-none-eabi-gcc.exe`、同目录 `arm-none-eabi-gdb.exe` |
| [CMake](https://github.com/Kitware/CMake/releases/tag/v3.31.8) | 3.31.8，配置交叉编译并生成 Ninja 构建规则 | `cmake-3.31.8-windows-x86_64.zip` | `.tools/cmake/bin/cmake.exe` |
| [Ninja](https://github.com/ninja-build/ninja/releases/tag/v1.13.1) | 1.13.1，执行并行和增量构建 | `ninja-win.zip` | `.tools/ninja/ninja.exe` |
| [clangd](https://github.com/clangd/clangd/releases/tag/21.1.8) | 21.1.8，补全、跳转、诊断和索引 | `clangd-windows-21.1.8.zip` | `.tools/clangd/bin/clangd.exe` |
| [xPack OpenOCD](https://github.com/xpack-dev-tools/openocd-xpack/releases/tag/v0.12.0-7) | 0.12.0-7，ST-Link 通信、烧录和 GDB Server | `xpack-openocd-0.12.0-7-win32-x64.zip` | `.tools/openocd/bin/openocd.exe` 及 `.tools/openocd/openocd/scripts/` |
| [STM32H7xx DFP](https://www.keil.com/pack/Keil.STM32H7xx_DFP.3.0.0.pack) | 3.0.0，只提取 H743 的 SVD 供外设视图使用 | `Keil.STM32H7xx_DFP.3.0.0.pack` | `.tools/svd/STM32H743.svd` |

**仓库已包含** [STM32H7 HAL](../Drivers/STM32H7xx_HAL_Driver/)、[CMSIS](../Drivers/CMSIS/)、[FreeRTOS 10.3.1](../Middlewares/Third_Party/FreeRTOS/Source/)、[MAVLink C 头文件](../Middlewares/Third_Party/common/) 和传感器驱动。GCC 构建直接使用这些文件。Keil、STM32CubeMX 和 STM32CubeProgrammer 均非这条构建链的前置条件。

**按需安装** [ST-Link Windows 驱动 STSW-LINK009](https://www.st.com/en/development-tools/stsw-link009.html) 用于实板，QGroundControl 用于 MAVLink Inspector。主机回归测试另需 Python 3 和 MSVC C++ Build Tools 或本机 GCC，详见[测试说明](../README.md#测试与验证)。

## 3. VS Code 配置文件和扩展

[扩展清单](../.vscode/extensions.json)记录六个直接安装项。表中版本来自配置验证时的 Windows 环境，脚本按扩展 ID 安装，未锁定扩展版本。

| 扩展及已验证版本 | Marketplace ID | 用途 |
| --- | --- | --- |
| clangd 0.6.0 | [llvm-vs-code-extensions.vscode-clangd](https://marketplace.visualstudio.com/items?itemName=llvm-vs-code-extensions.vscode-clangd) | 调用本地 clangd，负责 C/C++ 语义分析 |
| CMake Tools 1.25.10 | [ms-vscode.cmake-tools](https://marketplace.visualstudio.com/items?itemName=ms-vscode.cmake-tools) | 识别 Presets、选择配置与构建目标 |
| CMake 0.0.17 | [twxs.cmake](https://marketplace.visualstudio.com/items?itemName=twxs.cmake) | CMake 文件语法支持 |
| Cortex-Debug 1.12.1 | [marus25.cortex-debug](https://marketplace.visualstudio.com/items?itemName=marus25.cortex-debug) | 连接 OpenOCD、Arm GDB、断点及 Cortex Live Watch |
| Task Buttons 1.4.2 | [spencerwmiles.vscode-task-buttons](https://marketplace.visualstudio.com/items?itemName=spencerwmiles.vscode-task-buttons) | 在底栏显示构建、清理、烧录及 STM32 菜单 |
| Serial Monitor 0.13.1 | [ms-vscode.vscode-serial-monitor](https://marketplace.visualstudio.com/items?itemName=ms-vscode.vscode-serial-monitor) | 观察串口字节流。MAVLink 为二进制协议，消息内容宜用协议解析器查看 |

Cortex-Debug 配套扩展包括 `mcu-debug.debug-tracker-vscode`、`mcu-debug.memory-view`、`mcu-debug.peripheral-viewer`、`mcu-debug.rtos-views`。若缺少 MEMORY、XPeripherals 或 xRTOS 视图，先核对这些依赖。默认工作流使用 clangd，同一工作区若有两套 C/C++ 诊断，可在 STM32 配置文件中关闭重复的 IntelliSense。

手工检查或补装缺失扩展时，先确保已用 STM32 配置打开过工程。

```powershell
code --profile STM32 --list-extensions --show-versions
$ids = (Get-Content -Raw .vscode/extensions.json | ConvertFrom-Json).recommendations
foreach ($id in $ids) {
    code --profile STM32 --install-extension $id
}
```

## 4. 构建、索引与链接布局

```powershell
& .\.tools\cmake\bin\cmake.exe --preset Debug
& .\.tools\cmake\bin\cmake.exe --build --preset Debug --parallel
& .\.tools\cmake\bin\cmake.exe --preset Release
& .\.tools\cmake\bin\cmake.exe --build --preset Release --parallel
```

- [CMakePresets.json](../CMakePresets.json) 使用 Ninja，Debug 和 Release 分别写入 `build/Debug/`、`build/Release/`。重建可在构建命令末尾加 `--clean-first`，清理可用 `--target clean`。VS Code 中的 Ctrl+Shift+B 固定构建 Debug。
- [工具链文件](../cmake/arm-none-eabi.cmake) 优先查找工程内的工具。[CMakeLists.txt](../CMakeLists.txt) 配置 Cortex-M7、Thumb、`fpv5-d16`、硬浮点 ABI、GNU C11 和 Debug 的 `-Og -g3`。FreeRTOS 使用 GCC 的 `ARM_CM4F` 端口，启动汇编使用 STM32H743 的 GCC 版本。
- [.clangd](../.clangd) 从 `build/Debug/compile_commands.json` 读取每个编译单元的宏和包含目录，补充裸机 Arm 目标与 newlib 头文件。只构建 Release 时也应先配置一次 Debug。移动工程后用新路径重新生成构建目录，旧 CMake 缓存可能仍引用原路径。
- [链接脚本](../cmake/STM32H743VI_FLASH.ld) 从 `0x08000000` 使用 2 MiB Flash，主栈位于 128 KiB DTCM 顶部，数据和 FreeRTOS 堆位于 512 KiB AXI SRAM。USART2 RX、SPI4 TX、SPI4 RX 分别从 `0x24000000`、`0x24000200`、`0x24000220` 开始。链接断言检查布局，DMA1/2 缓冲区不可放入 DTCM。
- [工作区设置](../.vscode/settings.json) 只为 VS Code 集成终端扩展 PATH。外部 PowerShell 中使用上面的完整相对路径。工程含 UTF-8 和 GBK 文件，注释出现乱码时先用“重新打开并选择编码”确认原始编码。

## 5. 上板前自检

```powershell
& .\.tools\arm\bin\arm-none-eabi-gcc.exe --version
& .\.tools\arm\bin\arm-none-eabi-gdb.exe --version
& .\.tools\ninja\ninja.exe --version
& .\.tools\clangd\bin\clangd.exe --version
& .\.tools\openocd\bin\openocd.exe --version
Test-Path .\.tools\svd\STM32H743.svd
Test-Path .\build\Debug\compile_commands.json
Get-ChildItem .\build\Debug\fly_control_stm.*
```

两个路径检查都应为 `True`。确认输出包含 ELF、BIN、HEX、MAP。ELF 供图形化调试及烧录任务使用，BIN 是连续镜像，HEX 携带地址信息，MAP 用于核查链接段和符号。保持执行器动力断开，再按[调试指南](vscode-stm32.md)连接 ST-Link。

| 症状 | 处理 |
| --- | --- |
| 找不到 `code.cmd` | 在新终端运行 `Get-Command code.cmd`，检查 VS Code 安装目录中的 `bin` 是否在 PATH。可先使用 `-SkipEditor` |
| PowerShell 拒绝执行脚本 | 运行 `Get-ExecutionPolicy -List` 查明限制来源。遵守本机策略，必要时使用上表手工解压工具、手工安装扩展后运行 CMake 命令 |
| 头文件全红或宏跳转错误 | 打开正确的根目录，先生成 Debug 编译数据库，再执行命令面板中的 `clangd: Restart language server` |
| 底栏缺少按钮 | 核对 STM32 配置及 Task Buttons，检查仓库的工作区信任状态。也可通过“任务 → 运行任务”直接运行 [tasks.json](../.vscode/tasks.json) 中的任务 |
| CMake 提示源目录与缓存不符 | 关闭相关进程，备份并移开对应的旧 `build/Debug` 或 `build/Release` 目录，再重新配置该预设 |
| 出现 `ninja: no work to do.` | 已是最新构建。若刚加了新文件，检查源文件是否列入 CMake，以及编辑内容是否已保存 |
| OpenOCD 找不到配置文件 | 检查 `.tools/openocd/openocd/scripts/target/stm32h7x_dual_bank.cfg` 和 [工程配置](../openocd/stm32h743.cfg)。仅拷贝可执行文件会缺失脚本目录 |
