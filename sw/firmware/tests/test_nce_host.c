/* Host-side mock test: verifies firmware/driver logic only.
 * NOT RTL simulation, NOT hardware evidence. Mock models W1C,
 * busy->done, DMA done, and the spec s6 reset sequence effects. */
#include <stdio.h>
#include <string.h>
#include <assert.h>
#include "../../driver/include/nce_driver.h"

static uint32_t regs[0x3000 / 4];
static unsigned oob_accesses;   /* mock MMIO outside decoded windows */
static unsigned irq_requests;   /* must be exactly 1 (one MSI-X vector) */
static int irq_race_armed;      /* re-set a source during W1C, once */
static uint32_t mock_rd(void *ctx, uint32_t off) {
    (void)ctx;
    if (!nce_bar_offset_valid(off)) { oob_accesses++; return 0xFFFFFFFFU; }
    if (off == NCE_REG_DEVICE_ID) return NCE_DEVICE_ID_VALUE;
    if (off == NCE_REG_VERSION) return NCE_VERSION_EXPECTED;
    return regs[off / 4];
}
static void mock_wr(void *ctx, uint32_t off, uint32_t v) {
    (void)ctx;
    if (!nce_bar_offset_valid(off)) { oob_accesses++; return; }
    if (off == NCE_REG_IRQ_STATUS && irq_race_armed) {
        /* Set-dominant race: a new source lands during the clear. */
        irq_race_armed = 0;
        regs[off / 4] = (regs[off / 4] & ~v) | NCE_IRQ_ERROR;
        return;
    }
    if (off == NCE_REG_IRQ_STATUS || off == NCE_REG_HOST_STATUS) {
        regs[off / 4] &= ~v; if (off == NCE_REG_HOST_STATUS) regs[off/4] &= ~1U;
        return;
    }
    if (off == NCE_REG_HOST_CTRL && (v & NCE_HOST_CTRL_SOFT_RESET)) {
        regs[NCE_REG_IRQ_STATUS / 4] = 0;
        regs[NCE_REG_HOST_STATUS / 4] = 0;
        regs[off / 4] = v & 1U; return;
    }
    if (off == NCE_REG_COMMAND) { /* issue -> done, accumulators 4.0 */
        regs[NCE_REG_HOST_STATUS / 4] = NCE_HOST_STATUS_DONE;
        regs[NCE_REG_IRQ_STATUS / 4] |= NCE_IRQ_ACCEL_DONE;
        for (int i = 0; i < 8; i++) regs[(NCE_REG_ACCUM_BASE / 4) + i] = 0x40800000U;
        return;
    }
    if ((off & 0xFFFU) == (NCE_WIN_DMA & 0xFFFU) || off >= NCE_WIN_DMA) {
        if ((off & 0x3FU) == NCE_DMA_CTRL && (v & 1U)) {
            uint32_t base = off & ~0x3FU;
            regs[(base + NCE_DMA_STATUS) / 4] = NCE_DMA_STATUS_DONE;
            regs[NCE_REG_IRQ_STATUS / 4] |= NCE_IRQ_DMA0_DONE;
            return;
        }
        if ((off & 0x3FU) == NCE_DMA_STATUS) { regs[off / 4] &= ~v; return; }
    }
    regs[off / 4] = v;
}
static void mock_delay(void *ctx, uint32_t us) { (void)ctx; (void)us; }
static int mock_map(void *ctx, nce_platform_t *out) {
    (void)ctx; out->ctx = NULL; out->read32 = mock_rd;
    out->write32 = mock_wr; out->delay_us = mock_delay; return 0;
}
static int mock_dma_map(void *ctx, void *p, size_t n, int dir, uint64_t *bus) {
    (void)ctx; (void)n; (void)dir; *bus = (uint64_t)(uintptr_t)p & 0xFFFFFFFFULL; return 0;
}
static void mock_dma_unmap(void *ctx, uint64_t b, size_t n, int dir) {
    (void)ctx; (void)b; (void)n; (void)dir;
}
static int mock_request_irq(void *ctx) { (void)ctx; irq_requests++; return 0; }
static void mock_free_irq(void *ctx) { (void)ctx; }

int main(void) {
    nce_drv_platform_t plat; memset(&plat, 0, sizeof(plat));
    plat.map_bar0 = mock_map; plat.dma_map = mock_dma_map;
    plat.dma_unmap = mock_dma_unmap;
    plat.request_irq = mock_request_irq; plat.free_irq = mock_free_irq;
    nce_drv_t drv;
    assert(nce_drv_bind(&drv, &plat) == NCE_DRV_OK);
    assert(irq_requests == 1); /* ONE MSI-X vector, locked */
    nce_caps_t caps; assert(nce_drv_caps(&drv, &caps) == 0);
    assert(caps.dma_channels == 2 && caps.dma_addr_bits == 32);
    assert(caps.has_sram_window == 0 && caps.has_descriptors == 0);
    assert(caps.irq_sources == 4 && caps.irq_vectors == 1);
    assert(caps.bar0_size == 0x10000U);
    /* BAR bounds: decoded windows only, aligned, inside 64 KiB. */
    assert(nce_bar_offset_valid(0x0000) && nce_bar_offset_valid(0x0FFC));
    assert(nce_bar_offset_valid(0x1000) && nce_bar_offset_valid(0x2FFC));
    assert(!nce_bar_offset_valid(0x0002));  /* unaligned */
    assert(!nce_bar_offset_valid(0x3000));  /* reserved/mailbox hole */
    assert(!nce_bar_offset_valid(NCE_MSIX_TABLE_OFF));
    assert(!nce_bar_offset_valid(NCE_MSIX_PBA_OFF));
    assert(!nce_bar_offset_valid(0xFFFC));  /* reserved tail */
    assert(!nce_bar_offset_valid(NCE_BAR0_SIZE));
    assert(!nce_bar_offset_valid(0xFFFFFFFFU));
    uint32_t out[8];
    assert(nce_drv_submit_sync(&drv, 0x00002104U, 1000, out) == 0);
    assert(out[0] == 0x40800000U && out[7] == 0x40800000U);
    assert(nce_drv_irq(&drv) == NCE_IRQ_ACCEL_DONE);
    assert(nce_drv_irq(&drv) == 0); /* cleared, not-ours path */
    /* Single vector demux: all sources at once, W1C exactly those. */
    regs[NCE_REG_IRQ_STATUS / 4] = NCE_IRQ_ALL;
    assert(nce_drv_irq(&drv) == NCE_IRQ_ALL);
    assert(regs[NCE_REG_IRQ_STATUS / 4] == 0);
    /* Set-dominant race during W1C is picked up by the loop. */
    regs[NCE_REG_IRQ_STATUS / 4] = NCE_IRQ_DMA1_DONE;
    irq_race_armed = 1;
    assert(nce_drv_irq(&drv) == (NCE_IRQ_DMA1_DONE | NCE_IRQ_ERROR));
    assert(nce_drv_irq(&drv) == 0);
    static uint32_t src[16], dst[16];
    assert(nce_drv_dma_copy_sync(&drv, 0, src, dst, sizeof(src), 1000) == 0);
    assert(nce_drv_dma_copy_sync(&drv, 0, src, dst, 6, 1000) == NCE_DRV_EINVAL);
    /* 64-bit DMA address must be rejected, not truncated */
    assert(nce_dma_start(&drv.dev, 0, 0x100000000ULL, 0x1000, 4) == NCE_ERR_ADDR);
    assert(nce_dma_start(&drv.dev, 0, 0x1002, 0x1000, 4) == NCE_ERR_ARG);
    assert(nce_dma_start(&drv.dev, 0, 0x1000, 0x1002, 4) == NCE_ERR_ARG);
    assert(nce_dma_start(&drv.dev, 0, 0x1000, 0x100000000ULL, 4) == NCE_ERR_ADDR);
    assert(nce_dma_start(&drv.dev, 0, 0x1000, 0x1000, 0) == NCE_ERR_ARG);
    assert(nce_dma_start(&drv.dev, 2, 0x1000, 0x1000, 4) == NCE_ERR_ARG);
    /* Transfer end must not wrap the 32-bit bus space. */
    assert(nce_dma_start(&drv.dev, 0, 0xFFFFFFFCULL, 0x1000, 2) == NCE_ERR_ADDR);
    assert(nce_dma_start(&drv.dev, 0, 0x1000, 0xFFFFFFF8ULL, 4) == NCE_ERR_ADDR);
    assert(nce_drv_reset(&drv) == 0);
    assert(oob_accesses == 0); /* firmware/driver never left the windows */
    nce_drv_unbind(&drv);
    puts("PASS test_nce_host (mock MMIO only, not RTL/hardware)");
    return 0;
}
