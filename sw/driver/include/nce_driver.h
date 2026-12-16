/* nce_driver.h -- OS-agnostic host driver skeleton (Phase 2 step 14).
 * No vendor specifics, no invented PCI IDs: vendor/device IDs are
 * platform inputs, not constants here. Locked (2026-12-15): single
 * 64-bit BAR0, 64 KiB; ONE MSI-X vector for all sources; PCIe Gen5
 * bridge on the carrier (lot of five), on-die endpoint deferred;
 * DMA is synchronous with CPU-stall handoff. Core logic reuses
 * firmware nce_host; the OS
 * binding (probe/remove, IRQ registration, DMA mapping, user ABI)
 * is stubbed behind platform ops returning NCE_DRV_ENOSYS until a
 * target OS + carrier are chosen. */
#pragma once
#include <stdint.h>
#include <stddef.h>
#include "../../firmware/include/nce_host.h"

#define NCE_DRV_OK       0
#define NCE_DRV_EINVAL  -22
#define NCE_DRV_ENOSYS  -38 /* OS binding not implemented yet */
#define NCE_DRV_EBUSY   -16
#define NCE_DRV_EIO     -5

/* Capability report for the host runtime: what THIS device/firmware
 * actually supports. Fields are 0 when the hardware does not exist;
 * runtime must not assume SerDes/SRAM/descriptors. */
typedef struct {
    uint32_t device_id;
    uint32_t version;
    uint32_t dma_channels;     /* 2 [RTL] */
    uint32_t dma_addr_bits;    /* 32 [RTL] */
    uint32_t irq_sources;      /* 4 bits [RTL] */
    uint32_t irq_vectors;      /* 1 MSI-X vector, locked */
    uint32_t bar0_size;        /* 64 KiB, single 64-bit BAR0, locked */
    uint32_t has_sram_window;  /* 0 today */
    uint32_t has_descriptors;  /* 0 today (register DMA only) */
    uint32_t max_in_flight;    /* pipeline depth 3 observed; counter 8-bit */
} nce_caps_t;

/* Platform ops supplied by the OS binding layer. */
typedef struct {
    void *ctx;
    /* Map the single 64-bit BAR0 (NCE_BAR0_SIZE) -> mmio callbacks.
     * Binding must verify the BAR is 64-bit and >= NCE_BAR0_SIZE and
     * reject any other BAR layout; BAR1 is its upper half, BAR2-5
     * must not be advertised. */
    int (*map_bar0)(void *ctx, nce_platform_t *out_plat);
    void (*unmap_bar0)(void *ctx);
    /* Streaming DMA map: returns device bus address; sync/unmap pair
     * mandatory (spec s3). dir: 0 = to-device, 1 = from-device. */
    int (*dma_map)(void *ctx, void *cpu_ptr, size_t bytes, int dir,
                   uint64_t *bus_addr_out);
    int (*dma_sync)(void *ctx, uint64_t bus_addr, size_t bytes, int dir);
    void (*dma_unmap)(void *ctx, uint64_t bus_addr, size_t bytes, int dir);
    /* IRQ: request exactly ONE MSI-X vector; its handler calls
     * nce_drv_irq(), which demultiplexes IRQ_STATUS. NULL = polling
     * only (bring-up). A binding that cannot provide one MSI-X
     * vector must fail here, not silently request more/fewer. */
    int (*request_irq)(void *ctx);
    void (*free_irq)(void *ctx);
} nce_drv_platform_t;

typedef struct {
    nce_dev_t dev;
    nce_drv_platform_t plat;
    int bound;
    /* Single-job serialisation in v1 skeleton. Pipelined submission
     * (up to pipeline depth) needs in-flight tracking + per-job
     * completion; deliberately not faked here. */
    int job_active;
} nce_drv_t;

int nce_drv_bind(nce_drv_t *drv, const nce_drv_platform_t *plat);
void nce_drv_unbind(nce_drv_t *drv);
int nce_drv_caps(nce_drv_t *drv, nce_caps_t *caps);
uint32_t nce_drv_irq(nce_drv_t *drv); /* returns source bits handled */
/* Synchronous v1 job path: submit one COMMAND word, wait, read back.
 * Operand loading via CSR/DMA is caller's, through firmware helpers. */
int nce_drv_submit_sync(nce_drv_t *drv, uint32_t command_word,
                        uint32_t timeout_us, uint32_t out_fp32[8]);
int nce_drv_dma_copy_sync(nce_drv_t *drv, unsigned ch,
                          void *src_cpu, void *dst_cpu, size_t bytes,
                          uint32_t timeout_us);
int nce_drv_reset(nce_drv_t *drv);
