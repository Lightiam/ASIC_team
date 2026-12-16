/* nce_host.c -- firmware skeleton implementing ADDRESS_MAP_BAR_SPEC.md.
 * Polling-first; IRQ enable is separate. No OS/vendor calls. */
#include "nce_host.h"

int nce_bar_offset_valid(uint32_t offset)
{
    if (offset & 3U) return 0;                 /* 32-bit aligned only */
    if (offset >= NCE_BAR0_SIZE) return 0;     /* outside BAR0 */
    if (offset < NCE_WIN_PERIPH + 0x1000U) return 1; /* decoded windows */
    return 0; /* reserved holes + MSI-X table/PBA: not firmware MMIO */
}

static uint32_t rd(nce_dev_t *d, uint32_t off) { return d->plat.read32(d->plat.ctx, off); }
static void wr(nce_dev_t *d, uint32_t off, uint32_t v) { d->plat.write32(d->plat.ctx, off, v); }

nce_status_t nce_probe(nce_dev_t *dev, const nce_platform_t *plat)
{
    if (!dev || !plat || !plat->read32 || !plat->write32 || !plat->delay_us)
        return NCE_ERR_ARG;
    dev->plat = *plat;
    dev->probed = 0;
    uint32_t id = rd(dev, NCE_REG_DEVICE_ID);
    if (id != NCE_DEVICE_ID_VALUE) /* includes all-ones = device gone */
        return NCE_ERR_ID;
    dev->version = rd(dev, NCE_REG_VERSION);
    /* SCRATCH link test: proves write+read path before trusting IRQ. */
    wr(dev, NCE_REG_SCRATCH, 0xA5A55A5AU);
    if (rd(dev, NCE_REG_SCRATCH) != 0xA5A55A5AU)
        return NCE_ERR_HW;
    dev->probed = 1;
    return NCE_OK;
}

nce_status_t nce_soft_reset(nce_dev_t *dev)
{
    if (!dev || !dev->probed) return NCE_ERR_ARG;
    /* Spec s6: mask, reset, flush accel, clear stickies, verify idle.
     * Soft reset alone does not clear busy/accumulators. */
    wr(dev, NCE_REG_IRQ_ENABLE, 0);
    wr(dev, NCE_REG_HOST_CTRL, 0);                 /* master off */
    (void)rd(dev, NCE_REG_HOST_CTRL);              /* flush posted writes */
    wr(dev, NCE_REG_HOST_CTRL, NCE_HOST_CTRL_SOFT_RESET); /* 0b10 */
    wr(dev, NCE_REG_CONTROL, NCE_CONTROL_ACCUM_CLEAR);    /* flush in-flight */
    wr(dev, NCE_REG_IRQ_STATUS, NCE_IRQ_ALL);
    wr(dev, NCE_REG_HOST_STATUS, NCE_HOST_STATUS_DONE | NCE_HOST_STATUS_ERROR);
    for (unsigned ch = 0; ch < NCE_DMA_CHANNELS; ch++)
        wr(dev, NCE_DMA_REG(ch, NCE_DMA_STATUS),
           NCE_DMA_STATUS_DONE | NCE_DMA_STATUS_ERROR);
    if (rd(dev, NCE_REG_HOST_STATUS) & NCE_HOST_STATUS_BUSY)
        return NCE_ERR_BUSY; /* clear did not flush: do not proceed */
    return NCE_OK;
}

void nce_irq_enable(nce_dev_t *dev, uint32_t mask)
{
    if (!dev || !dev->probed) return;
    wr(dev, NCE_REG_IRQ_STATUS, NCE_IRQ_ALL); /* drop stale before unmask */
    wr(dev, NCE_REG_IRQ_ENABLE, mask & NCE_IRQ_ALL);
    wr(dev, NCE_REG_HOST_CTRL, NCE_HOST_CTRL_IRQ_MASTER);
    (void)rd(dev, NCE_REG_HOST_CTRL);
}

void nce_irq_disable_all(nce_dev_t *dev)
{
    if (!dev || !dev->probed) return;
    wr(dev, NCE_REG_IRQ_ENABLE, 0);
    wr(dev, NCE_REG_HOST_CTRL, 0);
    (void)rd(dev, NCE_REG_HOST_CTRL); /* posted-write flush */
}

uint32_t nce_irq_handle(nce_dev_t *dev)
{
    if (!dev || !dev->probed) return 0;
    uint32_t seen = 0;
    for (int i = 0; i < 16; i++) { /* bounded; set-dominant W1C race */
        uint32_t st = rd(dev, NCE_REG_IRQ_STATUS) & NCE_IRQ_ALL;
        if (!st) break;
        wr(dev, NCE_REG_IRQ_STATUS, st); /* clear exactly what was read */
        seen |= st;
    }
    return seen; /* 0 = not ours (shared INTx) */
}

nce_status_t nce_submit_command(nce_dev_t *dev, uint32_t command_word)
{
    if (!dev || !dev->probed) return NCE_ERR_ARG;
    /* Clear stale done/error so wait_done observes this job. Caller
     * serialises jobs or tracks in-flight count if pipelining. */
    wr(dev, NCE_REG_HOST_STATUS, NCE_HOST_STATUS_DONE | NCE_HOST_STATUS_ERROR);
    (void)rd(dev, NCE_REG_STATUS); /* operand writes visible before start */
    wr(dev, NCE_REG_COMMAND, command_word);
    if (rd(dev, NCE_REG_HOST_STATUS) & NCE_HOST_STATUS_ERROR)
        return NCE_ERR_HW; /* rejected command; see LAST_ERROR */
    return NCE_OK;
}

int nce_is_busy(nce_dev_t *dev)
{
    if (!dev || !dev->probed) return 0;
    return (rd(dev, NCE_REG_HOST_STATUS) & NCE_HOST_STATUS_BUSY) != 0;
}

nce_status_t nce_wait_done(nce_dev_t *dev, uint32_t timeout_us)
{
    if (!dev || !dev->probed) return NCE_ERR_ARG;
    uint32_t waited = 0;
    for (;;) {
        uint32_t st = rd(dev, NCE_REG_HOST_STATUS);
        if (st & NCE_HOST_STATUS_ERROR) return NCE_ERR_HW;
        if ((st & NCE_HOST_STATUS_DONE) && !(st & NCE_HOST_STATUS_BUSY))
            return NCE_OK;
        if (waited >= timeout_us) return NCE_ERR_TIMEOUT;
        dev->plat.delay_us(dev->plat.ctx, 10);
        waited += 10;
    }
}

void nce_read_accumulators(nce_dev_t *dev, uint32_t out_fp32[8])
{
    if (!dev || !dev->probed || !out_fp32) return;
    for (int i = 0; i < 8; i++)
        out_fp32[i] = rd(dev, NCE_REG_ACCUM_BASE + 4U * (uint32_t)i);
}

nce_status_t nce_dma_start(nce_dev_t *dev, unsigned ch,
                           uint64_t bus_src, uint64_t bus_dst,
                           uint32_t len_words)
{
    if (!dev || !dev->probed || ch >= NCE_DMA_CHANNELS || len_words == 0)
        return NCE_ERR_ARG;
    if ((bus_src & 3U) || (bus_dst & 3U)) return NCE_ERR_ARG;
    if (bus_src > 0xFFFFFFFFULL || bus_dst > 0xFFFFFFFFULL)
        return NCE_ERR_ADDR; /* 32-bit DMA [RTL]: bounce/translate upstream */
    /* End-of-transfer must not wrap the 32-bit bus address space. */
    uint64_t span = (uint64_t)len_words * 4ULL;
    if (bus_src + span > 0x100000000ULL || bus_dst + span > 0x100000000ULL)
        return NCE_ERR_ADDR;
    if (rd(dev, NCE_DMA_REG(ch, NCE_DMA_STATUS)) & NCE_DMA_STATUS_BUSY)
        return NCE_ERR_BUSY; /* software exclusion; no reprogram while active */
    wr(dev, NCE_DMA_REG(ch, NCE_DMA_STATUS),
       NCE_DMA_STATUS_DONE | NCE_DMA_STATUS_ERROR);
    wr(dev, NCE_DMA_REG(ch, NCE_DMA_SRC), (uint32_t)bus_src);
    wr(dev, NCE_DMA_REG(ch, NCE_DMA_DST), (uint32_t)bus_dst);
    wr(dev, NCE_DMA_REG(ch, NCE_DMA_LEN), len_words);
    (void)rd(dev, NCE_DMA_REG(ch, NCE_DMA_LEN)); /* flush before START */
    wr(dev, NCE_DMA_REG(ch, NCE_DMA_CTRL), NCE_DMA_CTRL_START);
    return NCE_OK;
}

nce_status_t nce_dma_wait(nce_dev_t *dev, unsigned ch, uint32_t timeout_us)
{
    if (!dev || ch >= NCE_DMA_CHANNELS) return NCE_ERR_ARG;
    uint32_t waited = 0;
    for (;;) {
        uint32_t st = rd(dev, NCE_DMA_REG(ch, NCE_DMA_STATUS));
        if (st & NCE_DMA_STATUS_ERROR) return NCE_ERR_HW; /* buffer undefined */
        if ((st & NCE_DMA_STATUS_DONE) && !(st & NCE_DMA_STATUS_BUSY))
            return NCE_OK;
        if (waited >= timeout_us) return NCE_ERR_TIMEOUT;
        dev->plat.delay_us(dev->plat.ctx, 10);
        waited += 10;
    }
}
