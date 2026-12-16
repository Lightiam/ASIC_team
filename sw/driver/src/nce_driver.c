/* nce_driver.c -- skeleton: real probe/reset/IRQ/submit logic over
 * nce_host; OS binding via platform ops (stubbed by caller). */
#include "../include/nce_driver.h"
#include <string.h>

int nce_drv_bind(nce_drv_t *drv, const nce_drv_platform_t *plat)
{
    if (!drv || !plat || !plat->map_bar0) return NCE_DRV_EINVAL;
    memset(drv, 0, sizeof(*drv));
    drv->plat = *plat;
    nce_platform_t mmio;
    int rc = plat->map_bar0(plat->ctx, &mmio);
    if (rc) return rc; /* includes ENOSYS from an unimplemented binding */
    if (nce_probe(&drv->dev, &mmio) != NCE_OK) {
        if (plat->unmap_bar0) plat->unmap_bar0(plat->ctx);
        return NCE_DRV_EIO;
    }
    if (nce_soft_reset(&drv->dev) != NCE_OK) {
        if (plat->unmap_bar0) plat->unmap_bar0(plat->ctx);
        return NCE_DRV_EIO;
    }
    if (plat->request_irq) { /* exactly one MSI-X vector, locked */
        rc = plat->request_irq(plat->ctx);
        if (rc) {
            if (plat->unmap_bar0) plat->unmap_bar0(plat->ctx);
            return rc;
        }
    }
    drv->bound = 1;
    return NCE_DRV_OK;
}

void nce_drv_unbind(nce_drv_t *drv)
{
    if (!drv || !drv->bound) return;
    nce_irq_disable_all(&drv->dev);
    if (drv->plat.free_irq) drv->plat.free_irq(drv->plat.ctx);
    if (drv->plat.unmap_bar0) drv->plat.unmap_bar0(drv->plat.ctx);
    drv->bound = 0;
}

int nce_drv_caps(nce_drv_t *drv, nce_caps_t *caps)
{
    if (!drv || !drv->bound || !caps) return NCE_DRV_EINVAL;
    memset(caps, 0, sizeof(*caps));
    caps->device_id = NCE_DEVICE_ID_VALUE;
    caps->version = drv->dev.version;
    caps->dma_channels = NCE_DMA_CHANNELS;
    caps->dma_addr_bits = 32;
    caps->irq_sources = 4;
    caps->irq_vectors = NCE_MSIX_VECTORS;
    caps->bar0_size = NCE_BAR0_SIZE;
    caps->has_sram_window = 0;
    caps->has_descriptors = 0;
    caps->max_in_flight = 3;
    return NCE_DRV_OK;
}

uint32_t nce_drv_irq(nce_drv_t *drv)
{
    if (!drv || !drv->bound) return 0;
    return nce_irq_handle(&drv->dev);
}

int nce_drv_submit_sync(nce_drv_t *drv, uint32_t command_word,
                        uint32_t timeout_us, uint32_t out_fp32[8])
{
    if (!drv || !drv->bound || !out_fp32) return NCE_DRV_EINVAL;
    if (drv->job_active) return NCE_DRV_EBUSY;
    drv->job_active = 1;
    int rc = NCE_DRV_OK;
    if (nce_submit_command(&drv->dev, command_word) != NCE_OK) rc = NCE_DRV_EIO;
    else if (nce_wait_done(&drv->dev, timeout_us) != NCE_OK) rc = NCE_DRV_EIO;
    else nce_read_accumulators(&drv->dev, out_fp32);
    drv->job_active = 0;
    return rc;
}

int nce_drv_dma_copy_sync(nce_drv_t *drv, unsigned ch,
                          void *src_cpu, void *dst_cpu, size_t bytes,
                          uint32_t timeout_us)
{
    if (!drv || !drv->bound || !src_cpu || !dst_cpu) return NCE_DRV_EINVAL;
    if (bytes == 0 || (bytes & 3U)) return NCE_DRV_EINVAL; /* word DMA */
    if (bytes / 4U > 0xFFFFFFFFULL) return NCE_DRV_EINVAL; /* LEN is 32-bit words */
    if (!drv->plat.dma_map || !drv->plat.dma_unmap) return NCE_DRV_ENOSYS;
    uint64_t bus_src = 0, bus_dst = 0;
    int rc = drv->plat.dma_map(drv->plat.ctx, src_cpu, bytes, 0, &bus_src);
    if (rc) return rc;
    rc = drv->plat.dma_map(drv->plat.ctx, dst_cpu, bytes, 1, &bus_dst);
    if (rc) { drv->plat.dma_unmap(drv->plat.ctx, bus_src, bytes, 0); return rc; }
    /* Streaming sync: CPU wrote src -> device; after DMA, device
     * wrote dst -> CPU. No-op on coherent hosts, still required. */
    if (drv->plat.dma_sync) {
        drv->plat.dma_sync(drv->plat.ctx, bus_src, bytes, 0);
        drv->plat.dma_sync(drv->plat.ctx, bus_dst, bytes, 1);
    }
    nce_status_t st = nce_dma_start(&drv->dev, ch, bus_src, bus_dst,
                                    (uint32_t)(bytes / 4U));
    if (st == NCE_OK) st = nce_dma_wait(&drv->dev, ch, timeout_us);
    if (drv->plat.dma_sync)
        drv->plat.dma_sync(drv->plat.ctx, bus_dst, bytes, 1);
    drv->plat.dma_unmap(drv->plat.ctx, bus_dst, bytes, 1);
    drv->plat.dma_unmap(drv->plat.ctx, bus_src, bytes, 0);
    return st == NCE_OK ? NCE_DRV_OK : NCE_DRV_EIO;
}

int nce_drv_reset(nce_drv_t *drv)
{
    if (!drv || !drv->bound) return NCE_DRV_EINVAL;
    drv->job_active = 0;
    return nce_soft_reset(&drv->dev) == NCE_OK ? NCE_DRV_OK : NCE_DRV_EIO;
}
