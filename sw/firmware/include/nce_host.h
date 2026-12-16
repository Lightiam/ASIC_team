/* nce_host.h -- bare-metal host-interface firmware skeleton (Phase 2).
 * Locked topology (2026-12-15): RV32I host core, AXI4-Lite/MMIO
 * fabric, ONE MSI-X vector, DMA with CPU-stall handoff, PCIe Gen5
 * bridge on the carrier for the lot of five, single 64-bit BAR0
 * (64 KiB); on-die PCIe endpoint deferred. None of the RV32I core,
 * carrier bridge, BAR, or MSI-X path exists in RTL/hardware yet;
 * this header is the software contract, not a readiness claim.
 *
 * Role-neutral, no vendor/OS specifics. Register offsets are the
 * BAR0/compact-window offsets from docs/fab_ready/ADDRESS_MAP_BAR_SPEC.md:
 * accel+host at +0x0000, DMA at +0x1000, peripherals at +0x2000.
 * On a raw AXI attach (no bridge) the platform mmio callbacks must
 * translate: +0x0000 -> 0x10000000, +0x1000 -> 0x20000000,
 * +0x2000 -> 0x30000000. The legacy AXI window (0x0) is not used:
 * host registers do not decode there.
 *
 * CSR offsets 0x000..0x138 mirror the generated register header
 * (47 regs, DEVICE_ID 0x4E434530). This file adds only host/DMA/IRQ
 * definitions and access helpers; it does not redefine CSR bits
 * beyond those verified against staged RTL/TB. CONTROL bit1 =
 * accumulator clear (verified in staged TB); other CONTROL bits are
 * NOT defined here until confirmed from the CSR backend source.
 */
#pragma once
#include <stdint.h>
#include <stddef.h>

#define NCE_DEVICE_ID_VALUE   0x4E434530U
#define NCE_VERSION_EXPECTED  0x00010000U /* check major only in probe */

/* Window bases (BAR0 offsets / compact map) */
#define NCE_WIN_ACCEL   0x0000U
#define NCE_WIN_DMA     0x1000U
#define NCE_WIN_PERIPH  0x2000U
#define NCE_BAR0_SIZE   0x10000U /* 64 KiB, locked; spec s2 */
#define NCE_MSIX_VECTORS 1U      /* locked: one vector, all sources */
#define NCE_MSIX_TABLE_OFF 0x4000U /* bridge-local, 16 B used */
#define NCE_MSIX_PBA_OFF   0x5000U /* bridge-local */

/* Accelerator CSR (subset used by firmware; full map in generated hdr) */
#define NCE_REG_DEVICE_ID    (NCE_WIN_ACCEL + 0x000U)
#define NCE_REG_VERSION      (NCE_WIN_ACCEL + 0x004U)
#define NCE_REG_CONTROL      (NCE_WIN_ACCEL + 0x008U)
#define NCE_REG_STATUS       (NCE_WIN_ACCEL + 0x00CU)
#define NCE_REG_COMMAND      (NCE_WIN_ACCEL + 0x010U)
#define NCE_REG_LAST_ERROR   (NCE_WIN_ACCEL + 0x024U)
#define NCE_REG_ACCUM_BASE   (NCE_WIN_ACCEL + 0x100U) /* 8 x FP32 */
#define NCE_CONTROL_ACCUM_CLEAR (1U << 1) /* verified; others TBD */

/* Host registers */
#define NCE_REG_IRQ_STATUS   (NCE_WIN_ACCEL + 0x028U) /* W1C */
#define NCE_REG_IRQ_ENABLE   (NCE_WIN_ACCEL + 0x02CU)
#define NCE_REG_SCRATCH      (NCE_WIN_ACCEL + 0x030U)
#define NCE_REG_HOST_CTRL    (NCE_WIN_ACCEL + 0x034U)
#define NCE_REG_HOST_STATUS  (NCE_WIN_ACCEL + 0x038U) /* busy RO, done/err W1C */

#define NCE_IRQ_ACCEL_DONE (1U << 0)
#define NCE_IRQ_DMA0_DONE  (1U << 1)
#define NCE_IRQ_DMA1_DONE  (1U << 2)
#define NCE_IRQ_ERROR      (1U << 3)
#define NCE_IRQ_ALL        0xFU

#define NCE_HOST_CTRL_IRQ_MASTER (1U << 0)
#define NCE_HOST_CTRL_SOFT_RESET (1U << 1) /* W1 pulse; write with bit0 intent */

#define NCE_HOST_STATUS_BUSY  (1U << 0)
#define NCE_HOST_STATUS_DONE  (1U << 1)
#define NCE_HOST_STATUS_ERROR (1U << 2)

/* DMA: 2 channels, stride 0x40, LEN in 32-bit words, 32-bit addrs */
#define NCE_DMA_CHANNELS 2U
#define NCE_DMA_CH_STRIDE 0x40U
#define NCE_DMA_REG(ch, off) (NCE_WIN_DMA + (ch) * NCE_DMA_CH_STRIDE + (off))
#define NCE_DMA_SRC    0x00U
#define NCE_DMA_DST    0x04U
#define NCE_DMA_LEN    0x08U /* words, must be > 0 */
#define NCE_DMA_CTRL   0x0CU /* bit0 START (W1) */
#define NCE_DMA_STATUS 0x10U /* bit0 busy/pending RO, bit1 done W1C, bit2 err W1C */
#define NCE_DMA_CTRL_START   (1U << 0)
#define NCE_DMA_STATUS_BUSY  (1U << 0)
#define NCE_DMA_STATUS_DONE  (1U << 1)
#define NCE_DMA_STATUS_ERROR (1U << 2)

/* Peripheral divider storage only -- no datapath exists. */
#define NCE_REG_UART_DIV (NCE_WIN_PERIPH + 0x000U)
#define NCE_REG_SPI_DIV  (NCE_WIN_PERIPH + 0x040U)
#define NCE_REG_I2C_DIV  (NCE_WIN_PERIPH + 0x080U)

typedef enum {
    NCE_OK = 0,
    NCE_ERR_ARG = -1,      /* bad argument (align/len/channel) */
    NCE_ERR_ID = -2,       /* DEVICE_ID mismatch / device gone (all-ones) */
    NCE_ERR_TIMEOUT = -3,
    NCE_ERR_HW = -4,       /* error sticky / rejected command */
    NCE_ERR_BUSY = -5,     /* channel or engine busy; retry or queue */
    NCE_ERR_ADDR = -6,     /* DMA bus address not representable in 32 bits */
} nce_status_t;

/* Platform hooks: the ONLY porting surface. read32/write32 take a
 * BAR0/compact offset (already translated by caller on raw AXI).
 * delay_us may be a busy-wait on bare metal. No OS calls in core. */
typedef struct {
    void *ctx;
    uint32_t (*read32)(void *ctx, uint32_t offset);
    void (*write32)(void *ctx, uint32_t offset, uint32_t value);
    void (*delay_us)(void *ctx, uint32_t us);
} nce_platform_t;

typedef struct {
    nce_platform_t plat;
    uint32_t version;
    int probed;
} nce_dev_t;

/* BAR/MMIO bounds: 4-byte aligned and inside a decoded window
 * (accel+host, DMA, peripherals). Reserved BAR holes, the MSI-X
 * table/PBA windows (bridge/OS-owned), and offsets >= NCE_BAR0_SIZE
 * are rejected: firmware must never touch them. */
int          nce_bar_offset_valid(uint32_t offset);
nce_status_t nce_probe(nce_dev_t *dev, const nce_platform_t *plat);
nce_status_t nce_soft_reset(nce_dev_t *dev); /* spec s6 sequence */
void         nce_irq_enable(nce_dev_t *dev, uint32_t mask);
void         nce_irq_disable_all(nce_dev_t *dev);
/* Single-vector handler: all sources arrive on the one MSI-X
 * vector; returns IRQ_STATUS bits observed (W1C-cleared, looped
 * until zero so a set-dominant race is not lost). */
uint32_t     nce_irq_handle(nce_dev_t *dev);
/* COMMAND write is the start; completes at issue, not completion. */
nce_status_t nce_submit_command(nce_dev_t *dev, uint32_t command_word);
nce_status_t nce_wait_done(nce_dev_t *dev, uint32_t timeout_us);
int          nce_is_busy(nce_dev_t *dev);
void         nce_read_accumulators(nce_dev_t *dev, uint32_t out_fp32[8]);
/* bus_src/bus_dst are device-visible bus addresses, 4B aligned,
 * len_words > 0. Caller owns cache sync (streaming model, spec s3). */
nce_status_t nce_dma_start(nce_dev_t *dev, unsigned ch,
                           uint64_t bus_src, uint64_t bus_dst,
                           uint32_t len_words);
nce_status_t nce_dma_wait(nce_dev_t *dev, unsigned ch, uint32_t timeout_us);
