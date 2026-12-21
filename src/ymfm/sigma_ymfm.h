#ifndef SIGMA_YMFM_H
#define SIGMA_YMFM_H
#include <stdint.h>
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct sigma_ymfm sigma_ymfm;
/* Absolute input ticks; timer A/B, native sample, PCM, bus at ties.
   RUN records: four LE u64 values (tick, opcode=0 bus write or 1 input, port, value).
   Status 1: argument error, 2: FIFO overflow; both before effects. */
sigma_ymfm *sigma_ymfm_create(uint32_t, uint32_t, uint32_t, uint32_t);
uint32_t sigma_ymfm_model(sigma_ymfm *);
void sigma_ymfm_rom(sigma_ymfm *, const uint8_t *);
uint32_t sigma_ymfm_frame_bytes(sigma_ymfm *);
int sigma_ymfm_input(sigma_ymfm *, uint64_t, uint32_t, uint32_t);
void sigma_ymfm_destroy(sigma_ymfm *);
void sigma_ymfm_reset(sigma_ymfm *);
uint64_t sigma_ymfm_time(sigma_ymfm *);
uint64_t sigma_ymfm_deadline(sigma_ymfm *);
void sigma_ymfm_state(sigma_ymfm *, uint8_t *, uint8_t *);
int sigma_ymfm_bus(sigma_ymfm *, uint64_t, uint32_t, uint32_t, int, uint8_t *);
int sigma_ymfm_run(sigma_ymfm *, const uint8_t *, size_t, uint64_t, uint8_t *, size_t, size_t *, size_t *, uint64_t *);
#ifdef __cplusplus
}
#endif
#endif
