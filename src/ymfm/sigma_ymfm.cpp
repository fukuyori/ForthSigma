#include "sigma_ymfm.h"
#include "ymfm_opn.h"
#include <new>
#include <algorithm>
#include <limits>
// MIN fidelity: native sample each 24 input ticks. Zero-order hold to the
// rational PCM clock. FM and each SSG output have gain 1/4, then int16 clip.
// All phases survive batch boundaries. No host clock is consulted.
struct sigma_ymfm : ymfm::ymfm_interface {
    uint32_t clock, rate;
    uint64_t now=0, native=24, pcm_index=1, busy=0;
    uint64_t timers[2]={UINT64_MAX,UINT64_MAX};
    bool irq=false;
    int32_t held=0;
    ymfm::ym2203 chip;
    sigma_ymfm(uint32_t c,uint32_t r):clock(c),rate(r),chip(*this) {
        chip.set_fidelity(ymfm::OPN_FIDELITY_MIN); chip.reset();
    }
    void ymfm_set_timer(uint32_t n,int32_t d) override {
        timers[n]=d<0 ? UINT64_MAX : now+uint32_t(d);
    }
    void ymfm_set_busy_end(uint32_t c) override { busy=now+c; }
    bool ymfm_is_busy() override { return now<busy; }
    void ymfm_update_irq(bool v) override { irq=v; }
    uint64_t pcm_time() const { return (pcm_index*clock+rate-1)/rate; }
    void advance(uint64_t end,const uint8_t *w,size_t count,uint8_t *out,size_t &used);
};
static uint64_t le(const uint8_t *p) {
    uint64_t v=0; for(unsigned i=0;i<8;i++) v|=uint64_t(p[i])<<(i*8); return v;
}
void sigma_ymfm::advance(uint64_t end,const uint8_t *w,size_t count,uint8_t *out,size_t &used) {
    size_t wi=0;
    for (;;) {
        uint64_t t=std::min(native,pcm_time());
        t=std::min(t,std::min(timers[0],timers[1]));
        if(wi<count) t=std::min(t,le(w+wi*24));
        if(t>end) break;
        now=t;
        for(unsigned n=0;n<2;n++) if(timers[n]==t) {
            timers[n]=UINT64_MAX; m_engine->engine_timer_expired(n);
        }
        if(native==t) {
            ymfm::ym2203::output_data v; chip.generate(&v);
            held=(v.data[0]+v.data[1]+v.data[2]+v.data[3])/4;
            held=std::max(-32768,std::min(32767,held)); native+=24;
        }
        while(pcm_time()==t) {
            if(out) { out[used*2]=uint8_t(held); out[used*2+1]=uint8_t(uint16_t(held)>>8); }
            ++used; ++pcm_index;
        }
        while(wi<count && le(w+wi*24)==t) {
            chip.write_address(uint8_t(le(w+wi*24+8)));
            chip.write_data(uint8_t(le(w+wi*24+16))); ++wi;
        }
    }
    now=end;
}
extern "C" sigma_ymfm *sigma_ymfm_create(uint32_t m,uint32_t c,uint32_t r) {
    if(m!=2203 || !c || !r || c>100000000 || r>100000000) return nullptr;
    return new(std::nothrow) sigma_ymfm(c,r);
}
extern "C" void sigma_ymfm_destroy(sigma_ymfm *p) { delete p; }
extern "C" void sigma_ymfm_reset(sigma_ymfm *p) {
    uint32_t c=p->clock,r=p->rate; p->~sigma_ymfm(); new(p) sigma_ymfm(c,r);
}
extern "C" int sigma_ymfm_batch(sigma_ymfm *p,const uint8_t *w,size_t n,uint64_t end,uint8_t *out,size_t cap,size_t *written) {
    if(!p || !written) return 1;
    *written=0;
    if(end<p->now || end>(uint64_t(1)<<36) || (n && !w) || n>SIZE_MAX/24) return 1;
    uint64_t prev=p->now;
    for(size_t i=0;i<n;i++) {
        uint64_t t=le(w+i*24);
        if(t<prev || t>end || le(w+i*24+8)>255 || le(w+i*24+16)>255) return 1;
        prev=t;
    }
    // quotient decomposition avoids end*rate overflow.
    uint64_t total=(end/p->clock)*p->rate+(end%p->clock)*p->rate/p->clock;
    uint64_t need=total-(p->pcm_index-1);
    if(need>cap || (need && !out)) return 2;
    p->advance(end,w,n,out,*written); return 0;
}
extern "C" int sigma_ymfm_status(sigma_ymfm *p,uint64_t t,uint8_t *s,uint8_t *irq) {
    if(!p || !s || !irq || t<p->now || t>(uint64_t(1)<<36)) return 1;
    size_t discarded=0; p->advance(t,nullptr,0,nullptr,discarded);
    *s=p->chip.read_status(); *irq=p->irq; return 0;
}
