# USTB FWMAV Controller

面向双电机、双舵机扑翼微型飞行器（Flapping-Wing Micro Air Vehicle，FWMAV）的飞控固件。主控 **STM32H743VIH6** 在 **FreeRTOS** 下完成 IMU 采集、姿态估计、光流与测距处理、飞行模式选择、闭环控制和四路 PWM 输出。遥控器与上位机通过 MAVLink 接入。

[VS Code 工具链与插件](docs/vscode-toolchain.md) · [调试与 Watch 清单](docs/vscode-stm32.md) · [IMU 接线与标定](docs/imu-migration.md) · [飞行模式](#飞行模式与控制) · [MAVLink 通信](#mavlink-通信) · [台架调试](#台架调试)

> [!WARNING]
> 上电会启动 PWM，F5 下载后会自动运行。连接 SWD、复位、打断点或调参前，**断开电机和舵机的动力电源**，只给主控供电，确认板子固定、探头共地、遥控为 B=0 和 C=0。调试暂停会中断控制循环，硬件定时器仍可能保持上一组 PWM。当前固件没有独立的遥控断流停机保护。

## 快速开始

Windows x64 需要 Git、PowerShell、VS Code 及可用的 `code.cmd`。首次使用请在 PowerShell 中执行下列命令。脚本下载约 650 MB 的工具包，校验后解压到工程内，编译 Debug 固件并配置 VS Code 的 `STM32` 配置文件。此步骤无需接板。
可以使用agent辅助编译环境的构建，提示词如下：文件夹里有一个以keil为编译器的项目，现在我想将其转入到vscode环境下编程与开发，用的stm32h743单片机，想创建gcc开发环境，编辑器用vscode，编译器用arm-gcc交叉编译工具链，vsc里打算用clandg做语言服务器，构建工具用cmake，构建下载烧录需要做成vscode的task(装个task buttons插件task就可以变成底部菜单的图标)，烧录调试使用openocd，调试用图形化插件cortex-debug，设置好一个vscode里命名为STM32的配置环境，安装常用的插件和包

```powershell
git clone https://github.com/HuangGL03/USTB-FWMAV-Controller.git
cd USTB-FWMAV-Controller
& .\tools\setup-windows.ps1
```

| 现在要做什么 | 操作 | 完成标志 |
| --- | --- | --- |
| 再次打开工程 | 在仓库根目录运行 `code --profile STM32 .` | 能看到底栏“构建、重建、清理、烧录、STM32” |
| 只编译 | 按 Ctrl+Shift+B 或点击“构建” | 生成 `build/Debug/fly_control_stm.elf`、`.hex`、`.bin`、`.map` |
| 检查接线 | 结束其他调试会话，点击底栏“STM32 → 检查 ST-Link 连接” | 输出芯片 ID 和 Flash 容量，本板为 2048 KiB |
| 烧录后直接运行 | 点击底栏“烧录” | OpenOCD 校验通过并复位，无调试会话 |
| 下载并看变量 | Ctrl+Shift+D 选择“STM32 · 下载并调试 (ST-Link)”，按一次 F5 | 自动构建、下载并运行，展开 Cortex Live Watch 查看变量 |
| 板上已有相同 Debug 固件 | 选择“STM32 · 附加调试 (不烧录)”并按 F5 | 不写 Flash。若 CPU 暂停，按 F5 继续 |

两个调试入口都使用本地 Debug ELF。更换固件或切换 Release 后先核对符号与板上镜像。纯命令行构建、离线缓存、驱动安装见[环境指南](docs/vscode-toolchain.md)。Keil 用户可直接查看 [Keil 构建](#keil-构建)。

## 工程目录

| 路径 | 内容 |
| --- | --- |
| [Core/](Core/) | 时钟、GPIO、串口、DMA、SPI、I²C、PWM、RTOS 任务创建及中断入口 |
| [application/](application/) | 姿态解算任务、飞行模式和混控、ADRC、MAVLink 收发、光流接收与快照 |
| [algorithm/](algorithm/) | 通用 PID、滤波、光流解算和光流模式参数 |
| [bsp/](bsp/) | 三款 IMU 的统一接口与驱动、SPL06、微秒时钟、板级 SPI 访问和软件环形缓冲区 |
| [Drivers/](Drivers/) | STM32H7 HAL、CMSIS 及其依赖 |
| [Middlewares/Third_Party/](Middlewares/Third_Party/) | FreeRTOS 10.3.1 和 MAVLink C 头文件 |
| [MDK-ARM/](MDK-ARM/) | Keil 工程、启动汇编与设备调试配置 |
| [fly_control_stm.ioc](fly_control_stm.ioc) | STM32CubeMX 外设及引脚配置 |
| [CMakeLists.txt](CMakeLists.txt) · [cmake/](cmake/) | GCC 构建源文件、交叉编译器、链接脚本及 FreeRTOS 调试辅助符号 |
| [.vscode/](.vscode/) · [openocd/](openocd/) | 工作区编辑设置、任务、底栏按钮、调试入口和 SWD 配置 |
| [tools/](tools/) · [tests/](tests/) | Windows 环境安装脚本和不接板的 IMU、INS 回归测试 |

## 运行架构

```mermaid
flowchart LR
    IMU["BMI088 · SPI1 / ICM45686、ICM42688P · SPI4"] --> ACQ["自动选用一颗 · 统一 IMU 采集"]
    ACQ --> INS["INS · 姿态解算"]
    BARO["可选 SPL06 · I²C2"] -.-> INS
    SENSOR["下视光流与测距 · USART2"] --> RX["FLOW_RX · DMA 环形接收"]
    RX --> EST["光流与离地高度估计"]
    INS --> EST
    GCS["遥控器 / 上位机 · USART3"] --> MAV["MAV_LINK · 指令解析与遥测"]
    MAV --> CTRL["FLY_CTRL · 模式、闭环与混控"]
    INS --> CTRL
    EST --> CTRL
    CTRL --> PWM["TIM3 电机 / TIM5 舵机"]
    INS --> MAV
    MAV --> GCS
```

[main.c](Core/Src/main.c) 初始化时钟与外设，启动 MAVLink 接收与 PWM，再创建任务并启动调度器。FreeRTOS 的节拍频率为 1 kHz。下表的延时是任务循环中的等待时间，实际执行间隔还包含本轮处理时间和调度延迟。

| 任务 | 优先级 | 栈大小（32 位字） | 调度与职责 |
| --- | --- | ---: | --- |
| `bmi_acq` / `icm_parse` | 最高（6） | 512 / 384 | 仅创建所选型号的采集任务。BMI088 每 1 ms 轮询，ICM 由 DRDY + DMA 唤醒解析 |
| `INS` | High | 512 | 启动时先等待 1 s，之后按 1 ms 节拍读取 IMU 快照，仅对新时间戳解算姿态。启用 SPL06 时每 20 ms 读取气压数据 |
| `FLY_CTRL` | Normal | 256 | 每轮延时 1 tick。复制光流快照、选择模式、计算控制量、写入 PWM |
| `FLOW_RX` | Normal | 512 | 接收期间每轮延时 2 tick。读取 USART2 循环 DMA 中的新字节并派发整帧 |
| `MAV_LINK` | Normal | 768 | 每轮延时 10 ms。排空 USART3 软件环形缓冲区，解析指令并按周期发送遥测 |
| `defaultTask` | Normal | 128 | CubeMX 默认任务 |

任务定义见 [freertos.c](Core/Src/freertos.c)，节拍及堆配置见 [FreeRTOSConfig.h](Core/Inc/FreeRTOSConfig.h)。USART2 使用 `MAVLINK_COMM_1` 和 512 字节循环 DMA 缓冲区，接收任务通过 DMA 回绕计数及 NDTR 定位新增字节。USART3 使用 `MAVLINK_COMM_0`，实际接收入口是 `HAL_UART_Receive_IT`，逐字节放入软件环形缓冲区。USART3 当前采用阻塞式串口发送。 [光流接收](application/flow_rx.c) · [DMA 接收实现](application/mavlink_port.c) · [USART3 收发](application/mavlink.c)

## 硬件与接口

| 外设 | 引脚及配置 | 用途 |
| --- | --- | --- |
| MCU | STM32H743VIH6，系统时钟 480 MHz | Cortex-M7 飞控主控 |
| SWD | PA13 SWDIO、PA14 SWCLK、GND、目标板 3.3 V 参考电压，按探头接线选接 NRST | ST-Link + OpenOCD，950 kHz |
| SPI1 | PA5 SCK、PA6 MISO、PD7 MOSI，加速度片选 PC15、陀螺片选 PB2 | BMI088 角速度和加速度采集 |
| SPI4 | PE12 SCK、PE13 MISO、PE14 MOSI、PE11 CS、PE15 DRDY，Mode 0，15 MHz | ICM45686 / ICM42688P，DMA2 Stream1 RX、Stream2 TX |
| I²C2 | PB10 SCL、PB11 SDA | 可选 SPL06 气压计，默认关闭 |
| USART2 | PD5 TX、PD6 RX，115200 baud，8N1 | 接收下视光流与测距模块的 MAVLink 数据 |
| USART3 | PD8 TX、PD9 RX，460800 baud，8N1 | 接收遥控及上位机指令，发送飞控遥测 |
| TIM3 | CH4 / PB1 左电机，CH3 / PB0 右电机 | 电调 PWM |
| TIM5 | CH2 / PA1 左舵机，CH1 / PA0 右舵机 | 舵机 PWM |

TIM3 和 TIM5 的 PWM 周期均为 20 ms。正常控制时，代码将电机指令映射为 1000–1900 μs 脉宽，将左右舵机指令限制在 500–1300 μs。停机分支写入双电机 1000 μs、双舵机 900 μs。 [外设配置](fly_control_stm.ioc) · [定时器初始化](Core/Src/tim.c) · [执行器输出](application/Aircraft_ctrl_task.c)

## 飞行模式与控制

遥控输入取自 USART3 的 `RC_CHANNELS_OVERRIDE`。CH1–CH4 分别对应横滚、俯仰、油门和偏航，原始范围按 1000–2000 映射。油门 `Left_Y` 为 0–100，其余三轴为 −100 到 100。检查开关时以 `elrs_data` 的解码值为准。

| 开关 | 通道 | 原始值 < 1200 | 1200–1800（含端点） | 原始值 > 1800 |
| --- | --- | ---: | ---: | ---: |
| B、C | CH6、CH7 | 0 | 1 | 2 |
| E、F | CH5、CH8 | 1 | 0 | 2 |

**模式优先级**决定下表何时生效。姿态无效时强制停机。进入光流模式后，只有 **B=0、C=0** 能停机，**B=2、C=0** 能切回普通 RUN，其余组合保持光流模式。未锁定光流模式时，按下表选择分支。

| 遥控组合 | 模式 | 控制行为 |
| --- | --- | --- |
| B=0，C=0 | 停机 `Aircraft_ZERO_FORCE` | 电机输出最小脉宽，舵机回中 |
| B=1，C=0 | 光流模式 `Aircraft_FLOW_RUN` | 默认由上位机直接给定俯仰与横滚，进入后可拨到 C=1 允许右杆接管。左横杆调整航向，测距有效且定高开启时跟踪固定离地高度 |
| B=2，C=0 | 手动飞行 `Aircraft_RUN` | 右杆给定姿态，油门杆给定基础推力。E=2 时使用高速操纵参数 |
| B=0，C=2 | `Aircraft_RUN_ADRC` | 保留姿态外环，使用 ADRC 计算三个轴的角速度控制输出 |
| B=2，C=2，E≠2 | 上位机辅助 `Aircraft_Auto` | 上位机提供滚转、俯仰目标及附加推力。遥控器保留基础油门和航向调整 |
| B=2，C=2，E=2 | 俯仰内环调试 `Aircraft_InRing_R` | 优先于 Auto。F=2 时根据油门改写 `PID_rate_pitch.Kp` |
| B=2，C=1 | 横滚外环调试 `Aircraft_OutRing_R` | F=2 时根据油门改写 `PID_control_roll.Kp` |
| 其余组合 | 停机 | 落入停机分支 |

姿态外环根据角度误差给出目标角速度，角速度内环产生控制量。普通飞行、上位机辅助和光流模式使用 PID 内环。混控用左右电机差动实现横滚，左右舵机差动实现俯仰，同向偏转实现偏航。手动飞行分支还包含横滚配平与试验性翻滚逻辑。两个调参分支只改写增益，可能保留之前的定时器输出，切换前必须断开动力。[遥控解码](application/mavlink.c) · [模式与混控](application/Aircraft_ctrl_task.c) · [ADRC](application/adrc.c)

### 姿态控制器初值

下表按 `Kp / Ki / Kd` 排列。初始化数组和运行中的 PID 对象分开存储。断点调参时看对象的 `set`、`fdb`、`out` 和 `Kp`，需要长期保留时再修改 [Aircraft_ctrl_task.c](application/Aircraft_ctrl_task.c) 中对应的初始化数组并重编译。

| 轴 | 角度外环 | 角速度内环 |
| --- | --- | --- |
| 横滚 | `PID_control_roll` · 3.2 / 0 / 0 | `PID_rate_roll` · 0.36 / 0 / 0.05 |
| 俯仰 | `PID_control_pitch` · 4.5 / 0 / 0 | `PID_rate_pitch` · 0.40 / 0 / 0.002 |
| 偏航 | `PID_control_yaw` · 7.6 / 0 / 0 | `PID_rate_yaw` · 0.48 / 0 / 0 |

### 姿态解算

上电按 **BMI088 → ICM45686 → ICM42688P** 的优先级自动识别并初始化，统一输出带微秒时间戳的加速度和角速度。三款 IMU 默认加载对应型号的手填零偏。BMI088 表沿用原工程的标定值，两款 ICM 表需填入各自的实测零偏。 [零偏表](bsp/imu/imu_calib.c) · [标定开关](bsp/bsp_config.h)

INS 将统一输出转换到原控制器使用的轴序和单位，通过 10 Hz 二阶低通后调用 Madgwick 算法。ICM45686 按 800 Hz 配置滤波，其他型号按 1000 Hz。积分步长取实际采样时间差，重复帧不重复积分。控制任务通过 `ins_get_snapshot()` 在临界区复制完整姿态。

| 观察对象 | 单位及符号 |
| --- | --- |
| `g_imu_live.accel`、`g_imu_live.gyro` | 统一采样，分别为 m/s²、rad/s。原始计数另存于 `raw_accel`、`raw_gyro` |
| `imu_data.INS_angle[0]` | 控制航向角，等于 `-g_yaw`，单位 ° |
| `imu_data.INS_angle[1]`、`[2]` | 俯仰、横滚角，分别为 `g_pitch - g_hover_pitch_zero_deg` 与 `g_roll - g_hover_roll_zero_deg`，单位 ° |
| `imu_data.INS_gyro` | 角速度为 °/s，控制器按自身轴序和符号取值 |
| `FlowAttitude_t`、MAVLink 航向 | 光流使用 rad 和 rad/s。航向遥测从四元数计算，单位 rad，比较控制航向前先换算符号和单位 |

悬停零点默认是俯仰 1.1°、横滚 2.1°。按样机记录修改 [INS_task.c](application/INS_task.c) 中对应初值并重新构建即可持久化。调试器修改 RAM 只在本次运行生效。光流测距投影采用安装基准，独立于悬停零点。当前六轴解算没有绝对航向参考，静置时 yaw 也可能缓慢漂移。

飞控等到首帧有效姿态后才按遥控开关选择飞行模式。启动失败、标定失败或姿态无效时进入停机分支。已经有有效姿态时，采样暂停期间控制器继续使用最近一次有效姿态。型号识别、硬件连接、标定和测试说明见 [三款 IMU 迁移说明](docs/imu-migration.md)。 [INS 实现](application/INS_task.c) · [坐标示意图](Diagram%20of%20the%20coordinate%20system.jpg)

### 光流水平控制与定高

1. 光流估计将 `OPTICAL_FLOW_RAD` 的积分角位移按时间换算为角速度，用机载 IMU 消除镜头旋转造成的视野运动。换算成探头的平移速度后，再扣除探头绕旋转中心运动的速度，结合倾角和旋转中心升降速度，求得沿当前航向的前向、右向速度。
2. 高度估计可由 `OPTICAL_FLOW_RAD.distance` 或 `DISTANCE_SENSOR.current_distance` 更新。探头在旋转中心正下方 5.5 cm，定高使用旋转中心高度，按 `(斜距 + 0.055 m) × cos(roll) × cos(pitch)` 计算。光流速度解算使用 106 帧旋转中心高度的差分补偿升降分量。速度和高度分别低通，并使用独立的有效标志。
3. `FLOW_RUN_XY_VELOCITY_ENABLE=0` 时，上位机直接给定俯仰和横滚，两轴分别限幅到 ±30° 后送入姿态环。C=1 时，右杆超出死区即可接管，沿用普通 RUN 的摇杆到角度映射，回中后交回上位机。上位机指令缺失、停用或超过 1500 ms 时，目标角为 0°。若重新启用水平速度环，低通后的 X、Y 速度分别按 3.5、4.0 缩放后送入速度 PID，再由速度 PID 产生目标角。
4. 从 RUN 切入定高时，锁存切换帧的油门杆值作为悬停基准。基础推力按 `Left_Y × 5.40` 计算，范围为 0–540。例如 80% 油门对应 432。首次测距有效时，高度环用该值初始化积分，随后通过 P、I、D 修正推力，仍跟踪 1.0 m 的目标高度。测距有效期间移动油门杆不会重新设定基准，退出到 RUN 再次切入时重新取值。
5. P 项修正高度偏差，D 项抑制实际升降，I 项缓慢修正维持高度所需的基础推力。积分增量设有速率上限，推力限幅或限速时只允许积分朝减轻受限的方向变化。
6. 测距失效时，基础推力仍按限速过渡到手动回退值（油门杆值 × 3.40）。首次建立高度跟踪后若发生测距中断，恢复时用当时的限速后推力重新初始化积分。将 `FLOW_RUN_HEIGHT_ENABLE` 设为 0 可用手动油门保留当前水平控制方式。

观测有效性受斜距、倾角、积分时间和 IMU 数据时效等条件约束。速度和高度过期或无效时，快照将相应字段置为 `NaN`。光流质量值会保留供调试，当前速度有效性判定依据几何、时间及数值范围。 [观测快照](application/mavlink_flow.c) · [速度与高度解算](algorithm/optical_flow.c) · [闭环实现](application/Aircraft_ctrl_task.c)

## MAVLink 通信

支持 MAVLink common 消息。飞控从 USART3 发送 MAVLink 2，系统 ID 和组件 ID 均为 1。

### 接收消息

| 端口 | 消息 | ID | 处理方式 |
| --- | --- | ---: | --- |
| USART3 | `HEARTBEAT` | 0 | 保存最近一帧的来源系统 ID、组件 ID、心跳载荷、本机接收时间及累计接收数 |
| USART3 | `RC_CHANNELS_OVERRIDE` | 70 | 解析遥控通道、摇杆和开关 |
| USART3 | `SET_ATTITUDE_TARGET` | 82 | 将四元数解算为工程姿态角并保存推力，供 Auto 使用 |
| USART3 | `V2_EXTENSION` | 248 | 光流模式水平控制指令。当前解码俯仰角、横滚角、使能和采样时间回显 |
| USART2 | `OPTICAL_FLOW_RAD` | 106 | 光流积分量、积分时间、质量及该帧斜距 |
| USART2 | `DISTANCE_SENSOR` | 132 | 读取 `current_distance`，将厘米换算为米后更新高度 |

### QGC 速度环调试

当前编译配置 `MAVLINK_QGC_FLOW_DEBUG_ENABLE=0`，发送下节所述的 yaw 遥测。将其设为 `1` 并重新编译后，飞控通过 USART3 发送两路 `DEBUG_VECT`（ID 250），各 10 Hz，心跳为 1 Hz。期望与实测速度取自同一个飞控周期，单位 m/s。

| 组件 ID | 名称 | `x`（前向） | `y`（右向） | `z` |
| --- | --- | --- | --- | --- |
| 25 | `FLOW_SP` | 期望速度 | 期望速度 | 1 表示水平速度环正在使用该给定 |
| 26 | `FLOW_EST` | 速度反馈 | 速度反馈 | 1 表示速度观测有效 |

速度环启用时，`FLOW_EST` 显示 PID 实际使用的反馈值。当前直接姿态控制下，`FLOW_SP` 的速度给定为 `NaN`，`FLOW_EST` 显示滤波后的速度观测。可在 Cortex Live Watch 展开 `aircraft_control.flow_data.control`，观察实际送入姿态环的 `pitch_target_deg` 和 `roll_target_deg`。

`z=0` 时，该路的 `x`、`y` 为 `NaN`。从 QGC 的 **Analyze Tools → MAVLink Inspector** 打开系统 1，显示全部组件。把组件 25 和 26 的 `x` 加到同一张图，两个 `y` 加到另一张图。用遥控器调试时，先拨 `B=1、C=0` 进入光流模式，再拨 `C=1` 允许右杆接管。调试完成后将 `MAVLINK_QGC_FLOW_DEBUG_ENABLE` 改为 `0` 并重新编译烧录，即可恢复 yaw 遥测。 [调试开关](algorithm/flow_config.h) · [QGC MAVLink Inspector](https://docs.qgroundcontrol.com/Stable_V5.0/en/qgc-user-guide/analyze_view/mavlink_inspector.html)

### 飞控与电脑的 MAVLink 2 消息

以下为 `MAVLINK_QGC_FLOW_DEBUG_ENABLE=0` 时的通信组合。

| 方向 | 消息 | 频率 | 无签名帧大小 | 内容 |
| --- | --- | ---: | ---: | --- |
| 飞控 → 电脑 | `DEBUG`（254） | 5 Hz | 21 字节 | `ind=1` 表示 yaw，`value` 为前右下坐标约定的航向角，单位 rad，范围约为 −π 到 π。 `time_boot_ms` 为该姿态快照在飞控上的采样时间 |
| 电脑 → 飞控 | `V2_EXTENSION`（248） | 10 Hz | 最多 27 字节 | 期望姿态指令与时间回显 |
| 双向 | `HEARTBEAT`（0） | 各 1 Hz | 各 21 字节 | 系统识别。飞控在启动时立即发一帧 |

上述三类消息的原始流量上限为 `5 × 21 + 10 × 27 + 2 × 21 = 417` 字节/秒。ELRS 封装、重传及其他 MAVLink 消息另计，实际转发需联调验证。姿态快照无效或超过 100 ms 时跳过本次 yaw 遥测。飞控的发送周期由 `MAVLINK_YAW_PERIOD_MS` 和 `MAVLINK_HEARTBEAT_PERIOD_MS` 配置。 [发送实现](application/mavlink.c) · [MAVLink 2 序列化](https://mavlink.io/en/guide/serialization.html)

### 光流水平控制指令载荷

电脑发送 `V2_EXTENSION` 时，将 `message_type` 设为本工程约定的 **`0x8002`**，`target_network=0`，`target_system=1`，`target_component=1`。飞控也接受目标系统或组件为 0 的广播。以下偏移相对于该消息的 `payload` 数组，所有多字节数值使用小端编码。

| 字节偏移 | 类型 | 含义 |
| --- | --- | --- |
| 0 | `uint8` | 载荷版本，固定为 1 |
| 1 | `uint8` | 使能，0 将目标角置零，1 采用姿态指令 |
| 2–3 | `int16` | 期望俯仰，前倾为正，单位 0.01° |
| 4–5 | `int16` | 期望横滚，左滚为正，单位 0.01° |
| 6–9 | `uint32` | 回显最近一次 `DEBUG.ind=1` 的 `time_boot_ms`。收到第一帧 yaw 前可填 0 |

电脑端可用 Python 的 `struct.pack("<BBhhI", 1, enabled, pitch_cdeg, roll_cdeg, echo_ms)` 序列化，再将数组尾部补零至 249 字节交给 MAVLink 2 库。MAVLink 2 打包会裁剪尾部零，飞控按固定布局补回。停用时发送 `enabled=0, pitch_cdeg=0, roll_cdeg=0`。飞控按本机接收时间判断 1500 ms 超时，回显值记录在 `pc_data.flow_target_echo_ms`。将 `FLOW_RUN_XY_VELOCITY_ENABLE` 改为 1 并重新构建后，飞控接收 `0x8001`，两个 `int16` 恢复为前向和右向速度，单位 mm/s。心跳接收可通过 `mavlink_get_heartbeat_snapshot()` 读取。 [指令与心跳解析](application/mavlink.c) · [V2_EXTENSION 消息](https://mavlink.io/en/messages/common.html#V2_EXTENSION)

## 主要调试参数

光流解算、水平控制和定高参数集中在 [flow_config.h](algorithm/flow_config.h)。以下是仓库当前默认值，推力指令沿用工程内部量纲。

| 参数 | 当前值 | 用途 |
| --- | ---: | --- |
| `FLOW_RUN_HEIGHT_ENABLE` | 1 | 启用光流定高 |
| `FLOW_RUN_TARGET_HEIGHT_M` | 1.0 m | 旋转中心离地高度目标 |
| `FLOW_RUN_HEIGHT_KP/KI/KD` | 68.0 / 3.0 / 20.0 | 高度 P、I、D 增益，I 按秒积分，D 使用垂直速度 |
| `FLOW_RUN_HEIGHT_I_SLEW` | 3.5 /s | 高度积分项最大变化速率 |
| `FLOW_RUN_THRUST_MAX` | 540 | 定高模式混控前的基础推力上限 |
| `FLOW_RUN_THRUST_SLEW` | 250 /s | 混控前基础推力的变化率限制 |
| `FLOW_RUN_XY_VELOCITY_ENABLE` | 0 | 光流模式使用直接姿态指令 |
| `FLOW_RUN_ATTITUDE_MAX_DEG` | 30.0° | 上位机目标角的单轴限幅 |
| `FLOW_RUN_XY_MAX_MPS` | 3.0 m/s | 启用速度环时的单轴速度给定限值 |
| `FLOW_XY_FILTER_TAU_S` / `FLOW_HEIGHT_FILTER_TAU_S` | 0.07 s / 0.05 s | 水平速度及离地高度的低通时间常数 |
| `FLOW_RUN_VZ_FILTER_TAU_S` | 0.08 s | 高度差分得出的升降速度低通时间常数 |
| `FLOW_MIN_DISTANCE_M` / `FLOW_MAX_DISTANCE_M` | 0.08–4.0 m | 光流估计接受的斜距范围 |
| `FLOW_SENSOR_OFFSET_Z_M` | 0.055 m | 探头沿机体正下方距旋转中心的距离 |
| `FLOW_MIN_TILT_COS` | 0.5 | 高度与光流速度共用的倾角投影系数下限，对应 60° 合成倾角 |
| `FLOW_TIMEOUT_MS` / `FLOW_IMU_TIMEOUT_MS` | 100 ms / 10 ms | 光流与测距有效期、光流解算允许的 IMU 数据年龄 |

在 `aircraft_control.flow_data` 中对比原始和滤波后速度、高度及有效位。其 `control` 子结构提供控制目标、PID 输出和执行器 CCR。`flow_run.run_hover_thrust` 记录从 RUN 切入时的悬停推力，`PID_flow_height.Iout` 是包含初值的当前积分项，`flow_run.thrust` 是限速后的混控前推力指令。结合 `control.height_pid_active` 可区分测量失效、输出饱和与推力基准偏差。

## 台架调试

### 1. 先确认程序在运行

保持动力断开，机体按安装方向水平静置。按 F5 后等初始化完成，打开 **运行和调试 → Cortex Live Watch**。鼠标移到面板标题栏，点 `+` 每次添加一个全局表达式。结构体可逐层展开。面板配置为每秒刷新 2 次，这个数字只控制界面刷新。检查下列各项时至少比较两次采样。

| 检查顺序 | 表达式或路径 | 预期结果与定位方法 |
| --- | --- | --- |
| 识别 | `g_imu_selftest`、`g_imu_active_type` | `done=1` 后查看芯片 ID 和 `init_ok`，确认选中实际安装型号。多个 ID 同时命中时按优先级选择 |
| 采集 | `g_imu_status`、`g_imu_loop_count` | `running=1`，`sample_count` 和解算计数持续增加。SPI、DMA 启动或无效采样计数持续增长时先查总线 |
| 姿态 | `g_imu_init_ok`、`imu_data` | 初始化为 1、`IMU_init_flag=true`、`update_ms` 连续增加。轻缓改变单轴倾角，核对 `INS_angle` 的轴序、方向及回位 |
| 飞行状态 | `aircraft_control.aircraft_behaviour` | B=0、C=0 时为 `Aircraft_ZERO_FORCE`。控制任务读取的姿态见 `aircraft_control.IMU_data->IMU_init_flag` |
| 输出 | `aircraft_control.flow_data.control` | 查看 `motor_left_ccr`、`motor_right_ccr`、`servo_left_ccr`、`servo_right_ccr`。停机时分别为 1000、1000、900、900。可用示波器独立核实脉宽 |

### 2. 分开验证两条串口

1. **USART3 遥控和上位机**。按 460800、8N1 接收，检查系统 1 的心跳。保持停机组合，观察 `elrs_data.channels` 和 `B/C/E/F`。发送停用的 `V2_EXTENSION` 后，检查 `pc_data.flow_target_rx_count` 及 `flow_target_echo_ms`。`mavlink_num_test` 仅统计 `SET_ATTITUDE_TARGET`，不能用来判断所有 MAVLink 消息是否到达。
2. **USART2 光流和测距**。按 115200、8N1 检查模块，展开 `aircraft_control.flow_data`。先查 `flow_frame_count` 和 `range_frame_count`，再查 `velocity_valid` 和 `height_valid`。只收到 106 且其中斜距有效时，也可更新高度。仅 `online=1` 无法判断两路数据都有效。
3. **测量与控制分开看**。观测有效后查看 `control.flow_mode_active`、`xy_pid_active`、`height_pid_active`。默认直接姿态模式下 `xy_pid_active=0` 属于预期行为。使用示波器或逻辑分析仪核对引脚时继续保持执行器动力断开。

### 3. 断点与任务排查

用 F9 在源代码行切换断点，F5 继续，F10 单步跳过，F11 进入函数，Shift+F11 返回，Shift+F5 结束会话。局部变量要在相应栈帧中查看。单步或长时间暂停会改变控制时序，测采样率和超时时优先用 Live Watch。

| 想定位的问题 | 推荐入口 | 观察重点 |
| --- | --- | --- |
| 初始化失败或无姿态 | [INS_task.c](application/INS_task.c) 的 `start_imu`、`ins_process_sample` | 型号、偏置有效位和采样时间戳。启动失败时 INS 会挂起，修复后重启 |
| 收到串口字节却没有上位机目标 | [mavlink.c](application/mavlink.c) 的 `Mavlink_Msg_Handle`、`handle_pc_flow_extension` | 通道、消息 ID、协议版本、目标地址、消息类型及载荷长度 |
| 有高度但无速度 | [mavlink_flow.c](application/mavlink_flow.c) 的 `mavlink_flow_get_snapshot` 和 [optical_flow.c](algorithm/optical_flow.c) | 106 报文新鲜度、积分时间、斜距、倾角、IMU 时效 |
| 模式或输出异常 | [Aircraft_ctrl_task.c](application/Aircraft_ctrl_task.c) 的 `aricraft_behaviour_mode_set`、`aricraft_fly_ctrl`、`Motor_Output_Write` | 先看姿态有效位和模式，再对照目标、反馈、限幅与最终 CCR |

完整的 29 项实时表达式、5 项局部监视、旧符号映射和常见错误见[调试与 Watch 清单](docs/vscode-stm32.md)。

## 测试与验证

不接板时可在工程根目录运行下列测试，需要 Python 3 和主机 C 编译器。Windows 默认使用 MSVC C++ Build Tools，也可把 `HOST_CC` 指向能在电脑上运行所生成程序的本机 GCC。Arm 交叉编译器用于固件。

```powershell
py -3 tests/imu/run_tests.py
py -3 tests/ins/run_tests.py
```

| 范围 | 已核对的内容 |
| --- | --- |
| [IMU 驱动测试](tests/imu/run_tests.py) | 56 个场景，覆盖识别组合、失败回退、轮询、DMA、解码和标定 |
| [INS 测试](tests/ins/run_tests.py) | BMI088、ICM45686、ICM42688P 的轴序、单位、时间差、重复帧、计时回绕与异常恢复 |
| GCC 构建 | Debug 和 Release 均生成 ELF、BIN、HEX、MAP。链接脚本检查 USART2 和 SPI4 的 DMA 缓冲区布局 |
| 实板检查 | 在断开动力的 STM32H743 上完成 Debug 烧录校验和回读比对，附加调试验证 BMI088 采样、姿态数组、飞控状态与 PID 字段。其余两款 IMU 的实板采集和带动力联调仍待验证 |

## Keil 构建

1. 使用 Keil MDK-ARM 5 打开 [MDK-ARM/fly_control_stm.uvprojx](MDK-ARM/fly_control_stm.uvprojx)。工程配置使用 ARM Compiler 6.19 和 `Keil.STM32H7xx_DFP.3.0.0` 设备包。
2. 选择 `fly_control_stm` 目标并执行 **Rebuild**。输出位于 `MDK-ARM/fly_control_stm/`，其中 `fly_control_stm.axf` 用于调试，`fly_control_stm.hex` 用于烧录。
3. 退出占用 ST-Link 的调试会话，选择匹配的 SWD 探头和 STM32H743 Flash 算法。确认动力断开后再执行 **Download**。切换 IDE 时一并切换调试符号，避免把 Keil AXF 与 GCC ELF 混用。

[CubeMX 配置](fly_control_stm.ioc) 可用于查阅引脚和外设。任务定义、串口回调和部分外设初始化包含手工修改，重新生成代码时应检查这些文件的差异。

## 当前实现边界

- 光流模式默认接收姿态角并使用下视测距定高。可选速度环控制沿当前航向的前向、右向速度。系统没有全局位置闭环。在斜坡或地面高度突变处，测距跟随所观测的地面。光流速度也受纹理和光照影响。
- 可选的 SPL06 默认关闭，将 `BSP_ENABLE_SPL06` 设为 1 可启用采集和参考气压高度计算。当前气压高度修正量未叠加到电机输出。
- 当前模式选择没有独立的遥控断流超时停机判定。100 ms 的光流观测时效和 1500 ms 的水平目标超时各自只影响相应分支。已经发布有效姿态后，采样停更可能沿用旧快照，检查时需同时观察时间戳。
- 高度与姿态增益、IMU 偏置和执行器中位与当前样机有关。更换板卡、机械结构或传感器安装方向后，需重新核对轴向、零偏和输出行程。

## 代码来源与维护

工程沿用 [XUSTBfly_control](https://github.com/HuangGL03/XUSTBfly_control) 的飞控应用和 Keil 配置。IMU 驱动的参考版本见[迁移说明](docs/imu-migration.md)。第三方组件保留各自的版权声明和许可文件，包括 [CMSIS](Drivers/CMSIS/LICENSE.txt)、[STM32H7 HAL](Drivers/STM32H7xx_HAL_Driver/LICENSE.txt) 和 [FreeRTOS](Middlewares/Third_Party/FreeRTOS/Source/LICENSE)。新增源文件时同步维护 CMake 和 Keil 两份源文件列表。
