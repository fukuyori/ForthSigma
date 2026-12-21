#ifndef SIGMA_YMFM_H
#define SIGMA_YMFM_H
#include <stdint.h>
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct sigma_ymfm sigma_ymfm;
/* Wire writes are 24 bytes: LE uint64 tick, address, data (each a cell).
   Times <= 2^36, clock/rate 1..100000000; model 2203 only.
   Status 0 success, 1 invalid, 2 insufficient capacity; failures have no effects.
   End is inclusive; timers, native sample, PCM, writes in that order at ties.
   Writes at a sample boundary affect subsequent samples (also across batches).
   status() advances time and discards intervening PCM. */
sigma_ymfm *sigma_ymfm_create(uint32_t model, uint32_t clock, uint32_t rate);
void sigma_ymfm_destroy(sigma_ymfm *p);
void sigma_ymfm_reset(sigma_ymfm *p);
int sigma_ymfm_batch(sigma_ymfm *p, const uint8_t *writes, size_t count, uint64_t end,
                     uint8_t *pcm, size_t capacity_samples, size_t *written);
int sigma_ymfm_status(sigma_ymfm *p, uint64_t time, uint8_t *status, uint8_t *irq);
#ifdef __cplusplus
}
#endif
#endif
