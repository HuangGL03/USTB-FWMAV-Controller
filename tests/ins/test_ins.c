/* Exercise the real INS task, filters, fusion and snapshot readers on a host.
 * Only the scheduler, clocks and hardware-facing APIs are simulated. */
#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <math.h>
#include <setjmp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "task.h"
#include "imu_calib.h"
#include "bsp_config.h"
#include "spl06.h"

static uint64_t now_us;
static imu_type_t sensor;
static jmp_buf first_tick;
static unsigned barometer_init_calls;
volatile imu_status_t g_imu_status;
volatile imu_bias_t g_imu_bias;
I2C_HandleTypeDef hi2c2;

uint64_t bsp_time_us(void) { return now_us; }
uint32_t HAL_GetTick(void) { return (uint32_t)(now_us / 1000U); }
TickType_t xTaskGetTickCount(void) { return HAL_GetTick(); }
void vTaskDelay(TickType_t ticks) { now_us += ticks * 1000U; }
void vTaskSuspend(TaskHandle_t task) { (void)task; abort(); }
void vTaskDelayUntil(TickType_t *wake, TickType_t period)
{
    (void)wake;
    assert(period == 1U);
    longjmp(first_tick, 1);
}

uint8_t SPL06_Init(SPL06_t *dev, I2C_HandleTypeDef *bus)
{
    (void)dev;
    (void)bus;
    assert(g_imu_status.running && g_imu_bias.valid);
    ++barometer_init_calls;
    return 0;
}
void SPL06_Process_Data(SPL06_t *dev) { (void)dev; }
void SPL06_Start_Read_DMA(SPL06_t *dev) { (void)dev; }
bool imu_init(void) { return true; }
void imu_start(void) { g_imu_status.running = 1; }
imu_type_t imu_get_type(void) { return sensor; }
void imu_calib_load_stored(void) { g_imu_bias.valid = 1; }
void imu_calib_run(unsigned count) { assert(count > 0); g_imu_bias.valid = 1; }
bool imu_read(ImuData *out)
{
    /* This pre-calibration snapshot must never reach the attitude estimator. */
    memset(out, 0, sizeof(*out));
    out->timestamp = (uint32_t)now_us;
    return true;
}

/* Expose file-local sample processing to the test without adding a firmware API. */
#include "../../application/INS_task.c"

static void close_to(float actual, float expected, float tolerance)
{
    if (!(fabsf(actual - expected) <= tolerance)) {
        fprintf(stderr, "Expected %.7g +/- %.7g, got %.7g\n", expected, tolerance, actual);
        exit(EXIT_FAILURE);
    }
}

static void submit(ImuData *sample, uint32_t step)
{
    now_us += step;
    sample->timestamp = (uint32_t)now_us;
    assert(ins_process_sample(sample));
}

static void check_timing(unsigned hz, uint32_t period)
{
    IMU_data_t before, after;
    FlowAttitude_t flow;
    ImuData sample = {.gyro = {0, 0, 1}, .accel = {0, 0, 9.80665f}};
    /* First step of a 10 Hz Butterworth filter at the two possible rates. */
    submit(&sample, period);
    assert(ins_get_snapshot(&before) && ins_get_flow_attitude(&flow));
    const float b0 = hz == 800U ? 0.0014603163f : 0.0009446918f;
    close_to(flow.gyro_rads[2], b0, 1e-7f);
    close_to(before.INS_accel[2], b0 * 9.80665f, 1e-6f);

    /* Let the filters settle before measuring a known 1 rad/s yaw rate. */
    for (unsigned i = 1; i < hz / 4; ++i) submit(&sample, period);
    assert(ins_get_snapshot(&before));
    for (unsigned i = 0; i < hz / 4; ++i) submit(&sample, period);
    assert(ins_get_snapshot(&after));
    assert(after.sample_us < before.sample_us); /* Crossed the DWT timestamp wrap. */
    assert(after.sample_us - before.sample_us == 250000U);
    assert(after.update_ms < before.update_ms && after.update_ms - before.update_ms == 250U);
    close_to(after.INS_angle[0] - before.INS_angle[0], -14.323945f, 0.025f);
    close_to(after.INS_angle[1], -g_hover_pitch_zero_deg, 0.001f);
    close_to(after.INS_angle[2], -g_hover_roll_zero_deg, 0.001f);

    /* A second read must not integrate the same timestamp twice. */
    assert(!ins_process_sample(&sample));
    assert(ins_get_snapshot(&before));
    assert(memcmp(before.INS_quat, after.INS_quat, sizeof(after.INS_quat)) == 0);
    submit(&sample, 4U * period);
    assert(ins_get_snapshot(&after));
    close_to(after.INS_angle[0] - before.INS_angle[0], -4e-6f * period * 57.29578f, 0.008f);

    /* After a gap, the same sample remains usable without updating its timestamp. */
    now_us += 20000U;
    assert(!ins_process_sample(&sample));
    assert(ins_get_snapshot(&before) && ins_get_flow_attitude(&flow));
    assert(before.sample_us == after.sample_us);
    assert(before.update_ms == after.update_ms && flow.update_ms == after.update_ms);
    assert(memcmp(before.INS_quat, after.INS_quat, sizeof(after.INS_quat)) == 0);

    /* Accept the next sample even if it was delayed between acquisition and INS. */
    sample.timestamp += period;
    assert(ins_process_sample(&sample));
    assert(ins_get_snapshot(&after));
    assert(after.sample_us - before.sample_us == period);

    /* A long gap still advances the filter using one nominal integration step. */
    submit(&sample, period);
    assert(ins_get_snapshot(&before) && ins_get_flow_attitude(&flow));
    close_to(before.INS_angle[0] - after.INS_angle[0], -1e-6f * period * 57.29578f, 0.008f);
}

static void check_axes(unsigned hz, uint32_t period)
{
    IMU_data_t pid;
    FlowAttitude_t flow;
    ImuData sample = {.gyro = {0.15f, -0.23f, 0.37f}, .accel = {1, -2, 9.5f}};
    for (unsigned i = 0; i < hz / 3; ++i) submit(&sample, period);
    assert(ins_get_snapshot(&pid) && ins_get_flow_attitude(&flow));
    assert(pid.sample_us == sample.timestamp && pid.update_ms == flow.update_ms);
    assert(memcmp(pid.INS_quat, flow.quat, sizeof(flow.quat)) == 0);
    /* Legacy roll, pitch, yaw feedback is (-Z,-X,-Y) in degrees per second. */
    close_to(-pid.INS_gyro[2], -0.15f * 57.29578f, 0.01f);
    close_to(-pid.INS_gyro[0],  0.23f * 57.29578f, 0.01f);
    close_to(-pid.INS_gyro[1], -0.37f * 57.29578f, 0.01f);
    close_to(pid.INS_accel[0], -1.0f, 0.001f);
    close_to(pid.INS_accel[1],  2.0f, 0.001f);
    close_to(pid.INS_accel[2],  9.5f, 0.001f);
    close_to(flow.gyro_rads[0], -0.15f, 0.0001f);
    close_to(flow.gyro_rads[1],  0.23f, 0.0001f);
    close_to(flow.gyro_rads[2],  0.37f, 0.0001f);
    /* Manual hover zero affects controller angles while preserving range projection. */
    g_hover_pitch_zero_deg = -4.0f;
    g_hover_roll_zero_deg = 6.0f;
    submit(&sample, period);
    assert(ins_get_snapshot(&pid) && ins_get_flow_attitude(&flow));
    close_to(pid.INS_angle[1], g_pitch + 4.0f, 0.001f);
    close_to(pid.INS_angle[2], g_roll - 6.0f, 0.001f);
    close_to(flow.roll_rad * 57.29578f, g_roll - INS_ROLL_ALIGNMENT_DEG, 0.001f);
    close_to(flow.pitch_rad * 57.29578f, g_pitch - INS_PITCH_ALIGNMENT_DEG, 0.001f);

    now_us += period;
    sample.timestamp = (uint32_t)now_us;
    sample.gyro[0] = NAN;
    assert(!ins_process_sample(&sample));
    assert(!ins_get_snapshot(&pid) && !ins_get_flow_attitude(&flow));
    sample.gyro[0] = 0.15f;
    submit(&sample, period);
    assert(ins_get_snapshot(&pid) && ins_get_flow_attitude(&flow));
}

int main(int argc, char **argv)
{
    assert(argc == 2);
    if (!strcmp(argv[1], "ICM45686")) sensor = IMU_TYPE_ICM45686;
    else if (!strcmp(argv[1], "ICM42688")) sensor = IMU_TYPE_ICM42688;
    else if (!strcmp(argv[1], "BMI088")) sensor = IMU_TYPE_BMI088;
    else return EXIT_FAILURE;

    const unsigned hz = sensor == IMU_TYPE_ICM45686 ? 800U : 1000U;
    const uint32_t period = 1000000U / hz;
    /* Cross both 32-bit time bases 375 ms after the one-second startup delay. */
    now_us = (UINT64_C(1) << 32) * 1000U - 1375000U;
    if (setjmp(first_tick) == 0) INS_task(NULL);
    assert(barometer_init_calls == BSP_ENABLE_SPL06);
    IMU_data_t pid;
    FlowAttitude_t flow;
    assert(!ins_get_snapshot(&pid) && !ins_get_flow_attitude(&flow));
    check_timing(hz, period);
    check_axes(hz, period);
    printf("PASS: %s %u Hz, PID/flow axes, timing, wrap, sample gaps and recovery\n", argv[1], hz);
    return 0;
}
