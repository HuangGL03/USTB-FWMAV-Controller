# USTB FWMAV Controller · VS Code 调试与 Watch

[项目首页](../README.md) · [工具链、插件和离线安装](vscode-toolchain.md) · [IMU 接线与标定](imu-migration.md)

在包含 `CMakeLists.txt` 的工程根目录执行 `code --profile STM32 .`。窗口标题应包含 `STM32`。原 [Keil 工程](../MDK-ARM/fly_control_stm.uvprojx) 仍可独立使用。

> [!WARNING]
> 飞控启动时会输出 PWM。台架调试前断开电机和舵机动力，只给主控供电，保持板子静止。附加、复位、单步和断点都可能暂停控制循环。确认遥控 B=0、C=0，停机状态下仍有脉冲输出。

## ST-Link 连接

1. 按探头引脚定义连接 SWDIO → PA13、SWCLK → PA14、GND → GND。将探头的 VTref 输入接到目标板参考电压，区分参考输入和探头供电输出，避免两路电源互相供电。按需要连接 NRST。
2. 在 Windows 设备管理器确认 ST-Link 正常，关闭其他占用同一探头的 Keil、CubeProgrammer 或 GDB 会话。
3. 在底栏选择 **STM32 → 检查 ST-Link 连接**。此任务用 OpenOCD 读芯片 ID 和容量，不写 Flash。本次样板的 `DBGMCU_IDCODE` 为 `0x20036450`，Flash 为 2048 KiB。ID 高位可能随硅片修订变化。
4. 探头一旦报告目标电压过低，先检查板上 3.3 V、VTref 输入和地线。曾遇到板上 3.3 V 正常而 ST-Link 报约 0.88 V 的情况。需分别核对板端和探头端，不能仅凭能读到芯片 ID 判断供电可靠。

## 构建和上板

| 操作 | 用法 |
| --- | --- |
| 构建 Debug | 点击底栏“构建”或按 Ctrl+Shift+B。首次构建会生成 clangd 使用的 `build/Debug/compile_commands.json` |
| 重建、清理 | 底栏“重建”执行一次干净构建。“清理”清除 Debug 目标的构建产物 |
| 烧录 | 先结束占用 ST-Link 的调试会话。点击“烧录”会构建 Debug、写入、校验、复位并运行 |
| 连接检查、Release | 底栏“STM32”菜单提供连接检查、Debug 配置、Release 构建和烧录。可在“任务 → 运行任务”中找到[同一组任务](../.vscode/tasks.json) |
| 下载并调试 | 选择“STM32 · 下载并调试 (ST-Link)”，按一次 F5 即可构建、烧录并自动运行。需要停在 `main` 时，在入口行按 F9 设置断点 |
| 附加调试 | 板上已运行与本地 Debug ELF 对应的固件时，选择“STM32 · 附加调试 (不烧录)”并按 F5。若停核，按 F5 继续运行 |

F5 在已有暂停会话中表示继续。要应用新配置或重新下载，先 Shift+F5 结束当前会话。F9 切换断点，F6 暂停，F10 单步跳过，F11 单步进入，Shift+F11 返回。F5 自动运行仍会响应手动断点。

固件输出为 `build/Debug/` 或 `build/Release/` 下的 `fly_control_stm.elf`、`.bin`、`.hex` 和 `.map`。两个[图形调试配置](../.vscode/launch.json)都载入 Debug ELF。切换至 Release 或重新编译后，先确认板上镜像与符号匹配。新增源文件时同步更新 [CMakeLists.txt](../CMakeLists.txt)。

## Keil Watch 对照表

按 Ctrl+Shift+D 打开“运行和调试”。运行中看 **Cortex Live Watch**，点击结构体左侧箭头展开成员。面板按每秒 2 次请求刷新，实际速度取决于调试链路和展开的成员数。离线时显示 `not available`。表达式保存在本机 VS Code 工作区状态中。换电脑或更换工程路径后，可用相应面板的“+”逐个恢复下表中的表达式。

第一次打开新路径时建议先加 `g_imu_init_ok`、`g_imu_loop_count`、`imu_data` 和 `aircraft_control`。展开 `imu_data → INS_angle`，同时核对 `update_ms` 与解算计数是否增加。界面可直接输入 `imu_data.INS_angle[1]` 或 `PID_control_pitch.Kp`，便于仅监视一个成员。不要把 Keil 的 `,0x0A` 显示后缀一同输入。

迁移时原机的 Keil Watch 1 和 Watch 2 共 32 行，去重后共 27 项。17 项可直接实时读取，1 项按现有驱动映射，5 项需要在相应函数中暂停，还有 4 项无可读地址。Keil 的 `.uvoptx` 属于个人调试状态，未随仓库分发。下表含上述 18 项、保留的 7 项和 4 项补充读数，共 29 项。需要对照三轴角速度环时，还可单独添加 `PID_rate_roll`。

| Cortex Live Watch 分组 | 表达式 |
| --- | --- |
| 遥控、惯导、飞控、上位机 | `elrs_data`、`imu_data`、`aircraft_control`、`pc_data` |
| 姿态 PID | `PID_control_pitch`、`PID_rate_pitch`、`PID_control_roll`、`PID_control_yaw`、`PID_rate_yaw` |
| IMU 自检与采集 | `g_imu_selftest`、`g_imu_status` |
| BMI088 设备 | 原 `bmi08` 对应当前 [bmi088.c](../bsp/imu/bmi088.c) 中的 `s_dev`，类型为 `struct bmi08_dev` |
| 计数与定时器 | `mavlink_num_test`、`tim_5_1_test`、`tim_5_2_test` |
| 航向和俯仰偏置 | `set_yaw`、`now_yaw`、`pitch_bias` |
| 保留的姿态与运行状态 | `g_roll`、`g_pitch`、`g_yaw`、`g_imu_live`、`g_imu_loop_count`、`g_imu_init_ok`、`g_imu_active_type` |
| 补充的实时参考值 | `elrs_data.Left_X` 为遥控输入，`left_motor_pwm` 和 `right_motor_pwm` 为限幅后的输出指令，`flow_run.thrust` 为光流模式推力。这些值与下方的局部中间量含义不同 |

### 普通“监视”中的 5 项

展开“监视”，在 [Aircraft_ctrl_task.c](../application/Aircraft_ctrl_task.c) 对应函数内暂停并选中该栈帧。下表的行号针对当前 Debug 构建。超出作用域或寄存器已被复用时，GDB 可能显示“不可用”或 `optimized out`。

| 参考位置 | 表达式 |
| --- | --- |
| `aricraft_fly_ctrl`，约第 1835 行，基础推力计算后 | `aircraft_fly_ctrl`、`base_thrust`、`Left_X` |
| `Motor_Output_Write`，约第 1008 行，左右偏移计算后 | `left_pwm_offset`、`right_pwm_offset`，此时也可查看 `aircraft_fly_ctrl` |

### 本版无法读取的 4 项

- `dPITCH`、`dROLL` 在当前源码和 Debug ELF 中没有同名变量。实时姿态角可看 `g_pitch`、`g_roll`，不能据此推定旧变量的含义。
- `test_num`、`tim_5_3_test` 在 [main.c](../Core/Src/main.c) 定义，当前没有有效引用。Keil 与 GCC 的链接映射均显示已移除这两个数据段。

## 检查线程、内存与外设

- **调用堆栈 / xRTOS**。调度器启动后暂停，查看 `INS`、`FLY_CTRL`、`FLOW_RX`、`MAV_LINK` 及所选采集任务。停在 `tasks.c` 的空闲任务时，先选中关心的线程及栈帧。遇到停核后计数不更新，按 F5 继续。
- **MEMORY**。使用本次 ELF 或 MAP 给出的地址，按需查看 USART2 接收缓冲区 `0x24000000`。不同构建的普通变量地址可能变化。
- **XPeripherals**。展开 TIM3、TIM5，核对比较寄存器与 `aircraft_control.flow_data.control` 快照。TIM3 的 CCR4、CCR3 对应左右电机，TIM5 的 CCR2、CCR1 对应左右舵机。停机分支直接写定时器，`left_motor_pwm` 等中间变量可能仍是上次计算值。

## 常见现象

| 现象 | 先检查什么 |
| --- | --- |
| `not available` 或 `Failed to evaluate` | 确认调试会话已启动，调试控制台出现 `Started live-monitor-gdb session`。若暂停，F5 恢复并等待几次刷新。只有单个变量报错时检查大小写、作用域和 MAP 符号 |
| 全是零或 `IMU_TYPE_NONE` | 确认 CPU 在运行。INS 启动时先等待约 1 秒。仍为零时检查 `g_imu_selftest.done`、芯片 ID、`g_imu_status.start_result` 和 `g_imu_bias.valid` |
| 采样计数增长，某个 PID 输出不变 | 查看飞行模式、输入及 `set/fdb`。停机分支不执行正常的闭环计算，静态增益也可以长期保持相同值 |
| 进入 `main` 后停住 | 检查“断点”是否有手动断点，确认选择了当前工程的下载配置。结束旧会话后重启。附加会话可以单独按 F5 恢复 |
| 改过源码后行号或变量错位 | 结束会话并重建。若要更新板上固件，断开动力后选择下载并调试。附加模式不会把新 ELF 写到板上 |
| 普通监视提示 `optimized out` | 确认在 Debug 镜像对应的函数栈帧内，并将断点放在赋值后、最后一次使用前。即使使用 `-Og`，局部变量也可能只在部分指令位置可见 |
| 停在异常处理函数 | 记录调用栈、PC、LR 和 SCB 的 CFSR、HFSR，按有效位检查 BFAR、MMFAR。保存现场后再复位，避免丢失故障信息 |
| OpenOCD 无法占用 ST-Link | 检查 USB 数据线、驱动和现有调试会话，退出占用探头的工具后重试。烧录、连接检查和图形调试不能同时独占同一探头 |
