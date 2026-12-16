// ===========================================================================
// nce_regs.h -- NCE AXI4-Lite control/status register map
//
// GENERATED FROM RTL. Do not hand-edit.
//   source : rtl/bus/nce_axi_csr_backend.sv
//   tool   : sw/hal/tools/gen_regs.py
//
// Interface reality, because it is easy to assume otherwise:
//   * AXI4-Lite, 32-bit address. There is no PCIe in this design
//     (docs/spec/ARCHITECTURE.md defers it), so there is no BAR and no
//     fixed physical base. The base is wherever the integrator maps the
//     slave, which is why it is a constructor argument, not a constant.
//   * CSR offsets span 0x000..0x138 from the slave base (legacy
//     window) and are aliased at NCE_HOST_ACCEL_BASE+offset.
//     Host/DMA/peripheral registers exist ONLY at their region
//     bases below (nce_axi_host_if_top); the legacy window does
//     not decode them. The integrator must map a window covering
//     NCE_HOST_PERIPH_BASE or the host space is unreachable.
//   * Writes must be 32-bit aligned and use a full byte strobe.
//   * There are no thermal, laser, HBM or ECC registers. Those blocks
//     do not exist in this RTL.
// ===========================================================================

#pragma once

#include <stdint.h>

/* Identity. DEVICE_ID reads ASCII 'NCE0'. */
#define NCE_DEVICE_ID_VALUE   0x4E434530U
#define NCE_VERSION_VALUE     0x00010000U
#define NCE_REG_SPAN_BYTES    0x13CU

/* Offsets in bytes from the slave base. RW = accepted by the write
   decoder; RO = reads back, writes are rejected with an error. */
#define NCE_REG_DEVICE_ID              0x000U   /* RO */
#define NCE_REG_VERSION                0x004U   /* RO */
#define NCE_REG_CONTROL                0x008U   /* RW */
#define NCE_REG_STATUS                 0x00CU   /* RO */
#define NCE_REG_COMMAND                0x010U   /* RW */
#define NCE_REG_COMMAND_COUNT          0x014U   /* RO */
#define NCE_REG_COMMAND_ERROR_COUNT    0x018U   /* RO */
#define NCE_REG_EXECUTE_COUNT          0x01CU   /* RO */
#define NCE_REG_LAST_COMMAND           0x020U   /* RO */
#define NCE_REG_LAST_ERROR             0x024U   /* RO */
#define NCE_REG_VECTOR_CONFIG          0x040U   /* RW */
#define NCE_REG_VECTOR_STAGE_VALID     0x044U   /* RO */
#define NCE_REG_VECTOR_DATA0           0x060U   /* RW */
#define NCE_REG_VECTOR_DATA1           0x064U   /* RW */
#define NCE_REG_VECTOR_DATA2           0x068U   /* RW */
#define NCE_REG_VECTOR_DATA3           0x06CU   /* RW */
#define NCE_REG_VECTOR_DATA4           0x070U   /* RW */
#define NCE_REG_VECTOR_DATA5           0x074U   /* RW */
#define NCE_REG_VECTOR_DATA6           0x078U   /* RW */
#define NCE_REG_VECTOR_DATA7           0x07CU   /* RW */
#define NCE_REG_VECTOR_COMMIT          0x080U   /* RW */
#define NCE_REG_MATRIX_CONFIG          0x0A0U   /* RW */
#define NCE_REG_MATRIX_STAGE_VALID     0x0A4U   /* RO */
#define NCE_REG_MATRIX_DATA0           0x0C0U   /* RW */
#define NCE_REG_MATRIX_DATA1           0x0C4U   /* RW */
#define NCE_REG_MATRIX_DATA2           0x0C8U   /* RW */
#define NCE_REG_MATRIX_DATA3           0x0CCU   /* RW */
#define NCE_REG_MATRIX_DATA4           0x0D0U   /* RW */
#define NCE_REG_MATRIX_DATA5           0x0D4U   /* RW */
#define NCE_REG_MATRIX_DATA6           0x0D8U   /* RW */
#define NCE_REG_MATRIX_DATA7           0x0DCU   /* RW */
#define NCE_REG_MATRIX_COMMIT          0x0E0U   /* RW */
#define NCE_REG_ACCUMULATOR0           0x100U   /* RO */
#define NCE_REG_ACCUMULATOR1           0x104U   /* RO */
#define NCE_REG_ACCUMULATOR2           0x108U   /* RO */
#define NCE_REG_ACCUMULATOR3           0x10CU   /* RO */
#define NCE_REG_ACCUMULATOR4           0x110U   /* RO */
#define NCE_REG_ACCUMULATOR5           0x114U   /* RO */
#define NCE_REG_ACCUMULATOR6           0x118U   /* RO */
#define NCE_REG_ACCUMULATOR7           0x11CU   /* RO */
#define NCE_REG_VECTOR_VALID_MASK      0x120U   /* RO */
#define NCE_REG_MATRIX_VALID_MASK      0x124U   /* RO */
#define NCE_REG_LANE_INVALID           0x128U   /* RO */
#define NCE_REG_LANE_OVERFLOW          0x12CU   /* RO */
#define NCE_REG_LANE_UNDERFLOW         0x130U   /* RO */
#define NCE_REG_LANE_INEXACT           0x134U   /* RO */
#define NCE_REG_GLOBAL_FLAGS           0x138U   /* RO */

/* Host-interface space (nce_axi_host_if_top only), generated
   from rtl/host_if/lr_host_if_integrated.v. Absolute offsets
   from the same slave base as the CSR offsets above. */
#define NCE_HOST_ACCEL_BASE             0x10000000U
#define NCE_HOST_DMA_BASE               0x20000000U
#define NCE_HOST_PERIPH_BASE            0x30000000U
#define NCE_HOST_IRQ_STATUS             0x10000028U
#define NCE_HOST_IRQ_ENABLE             0x1000002CU
#define NCE_HOST_SCRATCH                0x10000030U
#define NCE_HOST_HOST_CTRL              0x10000034U
#define NCE_HOST_HOST_STATUS            0x10000038U
#define NCE_HOST_UART_DIV               0x30000000U
#define NCE_HOST_SPI_DIV                0x30000040U
#define NCE_HOST_I2C_DIV                0x30000080U
#define NCE_HOST_DMA_CH_STRIDE          0x40U
#define NCE_HOST_DMA_SRC_ADDR            0x00U   /* + ch*NCE_HOST_DMA_CH_STRIDE */
#define NCE_HOST_DMA_DST_ADDR            0x04U   /* + ch*NCE_HOST_DMA_CH_STRIDE */
#define NCE_HOST_DMA_LEN_WORDS           0x08U   /* + ch*NCE_HOST_DMA_CH_STRIDE */
#define NCE_HOST_DMA_CTRL                0x0CU   /* + ch*NCE_HOST_DMA_CH_STRIDE */
#define NCE_HOST_DMA_STATUS              0x10U   /* + ch*NCE_HOST_DMA_CH_STRIDE */
/* IRQ_STATUS/IRQ_ENABLE bits: 0 accel done, 1 DMA ch0,
   2 DMA ch1, 3 error. HOST_STATUS: 0 busy, 1 done, 2 error
   (done/error W1C). HOST_CTRL: 0 IRQ master, 1 soft reset. */

/* STATUS (0x00C) bits, from the RTL read path: command handshake and
   IEEE-754 exception flags. */
#define NCE_STATUS_CMD_READY                     (1U << 0)
#define NCE_STATUS_OPERAND_VALID                 (1U << 1)
#define NCE_STATUS_ACCUMULATOR_VALID             (1U << 2)
#define NCE_STATUS_ACCUMULATOR_UPDATE            (1U << 3)
#define NCE_STATUS_INVALID                       (1U << 4)
#define NCE_STATUS_OVERFLOW                      (1U << 5)
#define NCE_STATUS_UNDERFLOW                     (1U << 6)
#define NCE_STATUS_INEXACT                       (1U << 7)
#define NCE_STATUS_LAST_COMMAND_ERROR            (1U << 8)
#define NCE_STATUS_LAST_COMMAND_ERROR_CODE_SHIFT 9U
#define NCE_STATUS_LAST_COMMAND_ERROR_CODE_MASK  0x3U
#define NCE_STATUS_EXECUTE_ISSUE                 (1U << 11)
#define NCE_STATUS_CMD_ACCEPT                    (1U << 12)
