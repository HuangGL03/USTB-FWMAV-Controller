cmake_minimum_required(VERSION 3.21)
project(fly_control_stm LANGUAGES C ASM)

set(hal Drivers/STM32H7xx_HAL_Driver)
set(cmsis Drivers/CMSIS)
set(device ${cmsis}/Device/ST/STM32H7xx)
set(middleware Middlewares/Third_Party)
set(rtos ${middleware}/FreeRTOS/Source)
set(port ${rtos}/portable/GCC/ARM_CM4F)
set(linker_script "${CMAKE_CURRENT_SOURCE_DIR}/cmake/STM32H743VI_FLASH.ld")
set(startup_specs "${CMAKE_CURRENT_SOURCE_DIR}/cmake/stm32.specs")

# Keep the active Keil source set explicit. In particular, the alternative
# receiver drivers and the RVDS port must not be linked into this firmware.
add_executable(${PROJECT_NAME}
    ${device}/Source/Templates/gcc/startup_stm32h743xx.s
    Core/Src/main.c
    Core/Src/system_stm32h7xx.c
    Core/Src/gpio.c
    Core/Src/freertos.c
    Core/Src/dma.c
    Core/Src/i2c.c
    Core/Src/spi.c
    Core/Src/tim.c
    Core/Src/usart.c
    Core/Src/stm32h7xx_it.c
    Core/Src/stm32h7xx_hal_msp.c
    Core/Src/stm32h7xx_hal_timebase_tim.c

    ${hal}/Src/stm32h7xx_hal.c
    ${hal}/Src/stm32h7xx_hal_cortex.c
    ${hal}/Src/stm32h7xx_hal_dma.c
    ${hal}/Src/stm32h7xx_hal_dma_ex.c
    ${hal}/Src/stm32h7xx_hal_exti.c
    ${hal}/Src/stm32h7xx_hal_flash.c
    ${hal}/Src/stm32h7xx_hal_flash_ex.c
    ${hal}/Src/stm32h7xx_hal_gpio.c
    ${hal}/Src/stm32h7xx_hal_hsem.c
    ${hal}/Src/stm32h7xx_hal_i2c.c
    ${hal}/Src/stm32h7xx_hal_i2c_ex.c
    ${hal}/Src/stm32h7xx_hal_mdma.c
    ${hal}/Src/stm32h7xx_hal_pwr.c
    ${hal}/Src/stm32h7xx_hal_pwr_ex.c
    ${hal}/Src/stm32h7xx_hal_rcc.c
    ${hal}/Src/stm32h7xx_hal_rcc_ex.c
    ${hal}/Src/stm32h7xx_hal_spi.c
    ${hal}/Src/stm32h7xx_hal_spi_ex.c
    ${hal}/Src/stm32h7xx_hal_tim.c
    ${hal}/Src/stm32h7xx_hal_tim_ex.c
    ${hal}/Src/stm32h7xx_hal_uart.c
    ${hal}/Src/stm32h7xx_hal_uart_ex.c

    ${rtos}/croutine.c
    ${rtos}/event_groups.c
    ${rtos}/list.c
    ${rtos}/queue.c
    ${rtos}/stream_buffer.c
    ${rtos}/tasks.c
    ${rtos}/timers.c
    ${rtos}/CMSIS_RTOS/cmsis_os.c
    ${rtos}/portable/MemMang/heap_4.c
    ${port}/port.c
    $<$<CONFIG:Debug>:cmake/freertos_openocd.c>

    bsp/bmi08a.c
    bsp/bmi08g.c
    bsp/bmi08xa.c
    bsp/bmi088_mma.c
    bsp/common.c
    bsp/ringbuffer.c
    bsp/spl06.c
    bsp/bsp_platform.c
    bsp/imu/bmi088.c
    bsp/imu/icm42688p.c
    bsp/imu/icm45686.c
    bsp/imu/icm_acq.c
    bsp/imu/imu_api.c
    bsp/imu/imu_calib.c
    bsp/imu/imu_frame.c

    application/Aircraft_ctrl_task.c
    application/INS_task.c
    application/flow_rx.c
    application/mavlink_flow.c
    application/mavlink_port.c
    application/mavlink.c
    application/biquad_filter.c
    application/adrc.c
    algorithm/optical_flow.c
    algorithm/pid.c
    algorithm/AHRS_middleware.c
    algorithm/MahonyAHRS.c
    algorithm/filter.c
)
set_target_properties(${PROJECT_NAME} PROPERTIES
    SUFFIX ".elf" C_STANDARD 11 C_STANDARD_REQUIRED ON
    LINK_DEPENDS "${linker_script};${startup_specs}"
)
target_include_directories(${PROJECT_NAME} PRIVATE
    Core/Inc
    ${hal}/Inc ${hal}/Inc/Legacy ${device}/Include ${cmsis}/Include
    bsp bsp/imu
    ${rtos}/include ${rtos}/CMSIS_RTOS ${port}
    application algorithm
)
# MAVLink is generated code. Keep its include directories after the board headers.
target_include_directories(${PROJECT_NAME} SYSTEM PRIVATE
    ${middleware}/common ${middleware} ${middleware}/standard ${middleware}/minimal
)
target_compile_definitions(${PROJECT_NAME} PRIVATE
    STM32H743xx USE_HAL_DRIVER USE_PWR_LDO_SUPPLY ARM_MATH_CM7 __FPU_PRESENT=1U
)
set(cpu_flags -mcpu=cortex-m7 -mthumb -mfpu=fpv5-d16 -mfloat-abi=hard)
target_compile_options(${PROJECT_NAME} PRIVATE
    ${cpu_flags}
    $<$<COMPILE_LANGUAGE:C>:--specs=nano.specs;-ffunction-sections;-fdata-sections;-fno-strict-aliasing;-Wall>
    $<$<CONFIG:Debug>:-Og;-g3>
)
target_link_options(${PROJECT_NAME} PRIVATE
    ${cpu_flags}
    # ST's Reset_Handler replaces crt0. Retain the GCC init/fini support.
    --specs=nano.specs --specs=nosys.specs "--specs=${startup_specs}"
    "-T${linker_script}" "-Wl,-Map=${PROJECT_NAME}.map"
    -Wl,--gc-sections -Wl,--print-memory-usage
    $<$<CONFIG:Debug>:-Wl,--undefined=uxTopUsedPriority>
)
target_link_libraries(${PROJECT_NAME} PRIVATE m)

add_custom_command(TARGET ${PROJECT_NAME} POST_BUILD
    COMMAND "${CMAKE_OBJCOPY}" -O ihex $<TARGET_FILE:${PROJECT_NAME}> ${PROJECT_NAME}.hex
    COMMAND "${CMAKE_OBJCOPY}" -O binary $<TARGET_FILE:${PROJECT_NAME}> ${PROJECT_NAME}.bin
    COMMAND "${CMAKE_SIZE}" $<TARGET_FILE:${PROJECT_NAME}>
    BYPRODUCTS ${PROJECT_NAME}.hex ${PROJECT_NAME}.bin ${PROJECT_NAME}.map
    VERBATIM
)
