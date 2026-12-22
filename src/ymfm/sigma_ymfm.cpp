#include "sigma_ymfm.h"
#include "ymfm_opn.h"
#include <new>
#include <algorithm>
#include <limits>
#include <cstring>
// MED fidelity: YM2203 samples each 12 ticks; YM2608 each 24 ticks, so the FM engine is
// clocked at even intervals with each prescaler (6, 3 and 2). The first sample is
// at tick 0, so the FM engine is clocked at tick 0 and Timer B's first expiry follows it.
// Zero-order hold to the rational PCM clock; model-specific mixing below.
// All phases survive batch boundaries. No host clock is consulted.
struct sigma_ymfm : ymfm::ymfm_interface {
    uint32_t clock, rate, format, model;
    uint8_t *rom=nullptr, *mem=nullptr;
    bool rom_loaded=false; uint16_t latch=0;
    uint8_t pins[2]={255,255};
    uint64_t now=0, native=0, busy=0, pcm_due=0; __uint128_t pcm_index=1;
    uint8_t fifo[4096*16]; size_t head=0, queued=0;
    uint64_t timers[2]={UINT64_MAX,UINT64_MAX};
    bool irq=false;
    int32_t held=0, parts[4]={0,0,0,0};
    union Device {
        ymfm::ym2203 opn;
        ymfm::ym2608 opna;
        Device() {}
        ~Device() {}
    } chip;
    sigma_ymfm(uint32_t m,uint32_t c,uint32_t r,uint32_t f):clock(c),rate(r),format(f),model(m) {
        if(model==2608) {
            rom=new(std::nothrow) uint8_t[8192]();
            mem=new(std::nothrow) uint8_t[262144]();
            new(&chip.opna) ymfm::ym2608(*this);
            chip.opna.set_fidelity(ymfm::OPN_FIDELITY_MED); chip.opna.reset();
        } else {
            new(&chip.opn) ymfm::ym2203(*this);
            chip.opn.set_fidelity(ymfm::OPN_FIDELITY_MED); chip.opn.reset();
        }
        pcm_due=pcm_calc();
    }
    ~sigma_ymfm() {
        if(model==2608) chip.opna.~ym2608(); else chip.opn.~ym2203();
        delete[] rom; delete[] mem;
    }
    void write(uint32_t port,uint8_t value) {
        if(model==2608) {
            if(port==0) latch=value; else if(port==2) latch=uint16_t(0x100|value);
            // Without a rhythm ROM no rhythm key goes on, so the zero bytes are never decoded.
            if(port==1 && latch==0x10 && !rom_loaded && !(value&0x80)) value=0;
            chip.opna.write(port,value);
        } else chip.opn.write(port,value);
    }
    uint8_t read(uint32_t port) {
        return model==2608 ? chip.opna.read(port) : chip.opn.read(port);
    }
    uint8_t status() {
        return model==2608 ? chip.opna.read_status() : chip.opn.read_status();
    }
    uint32_t max_port() const { return model==2608 ? 3 : 1; }
    void ymfm_set_timer(uint32_t n,int32_t d) override {
        timers[n]=d<0 ? UINT64_MAX : now+uint32_t(d);
    }
    void ymfm_set_busy_end(uint32_t c) override { busy=now+c; }
    bool ymfm_is_busy() override { return now<busy; }
    void ymfm_update_irq(bool v) override { irq=v; }
    uint8_t ymfm_external_read(ymfm::access_class type,uint32_t address) override {
        if(model==2608 && type==ymfm::ACCESS_ADPCM_A) return rom ? rom[address & 0x1fff] : 0;
        if(model==2608 && type==ymfm::ACCESS_ADPCM_B) return mem ? mem[address & 0x3ffff] : 0;
        return type==ymfm::ACCESS_IO && address<2 ? pins[address] : 0;
    }
    void ymfm_external_write(ymfm::access_class type,uint32_t address,uint8_t value) override {
        if(model==2608 && type==ymfm::ACCESS_ADPCM_B && mem) mem[address & 0x3ffff]=value;
    }
    size_t frame_bytes() const { return model==2608 ? (format==2 ? 12 : 4) : (format==2 ? 16 : 2); }
    void encode(uint8_t *out) const {
        if(format==2) {
            for(unsigned n=0;n<(model==2608 ? 3u : 4u);n++) for(unsigned b=0;b<4;b++)
                out[n*4+b]=uint8_t(uint32_t(parts[n])>>(b*8));
        } else if(model==2608) {
            for(unsigned n=0;n<2;n++) {
                int32_t v=(parts[n]+parts[2])/2;
                v=std::max(-32768,std::min(32767,v));
                out[n*2]=uint8_t(v); out[n*2+1]=uint8_t(uint16_t(v)>>8);
            }
        } else {
            out[0]=uint8_t(held); out[1]=uint8_t(uint16_t(held)>>8);
        }
    }
    // The tick of the next PCM frame, kept so the 128-bit division runs once a frame.
    uint64_t pcm_calc() const { return uint64_t((__uint128_t(pcm_index)*clock+rate-1)/rate); }
    uint64_t pcm_time() const { return pcm_due; }
    void advance(uint64_t end, uint8_t *out=nullptr, size_t cap=0, size_t *used=nullptr);
    void frame() { size_t i=(head+queued)%4096; encode(fifo+i*frame_bytes()); ++queued; }
};
static uint64_t le(const uint8_t *p) {
    uint64_t v=0; for(unsigned i=0;i<8;i++) v|=uint64_t(p[i])<<(i*8); return v;
}
// Called only with storage reserved for every PCM frame through end.
void sigma_ymfm::advance(uint64_t end, uint8_t *out, size_t cap, size_t *used) {
    for (;;) {
        uint64_t t=std::min(std::min(native,pcm_time()),std::min(timers[0],timers[1]));
        if(t>end) break;
        now=t;
        for(unsigned n=0;n<2;n++) if(timers[n]==t) {
            timers[n]=UINT64_MAX; m_engine->engine_timer_expired(n);
        }
        if(native==t) {
            if(model==2608) {
                ymfm::ym2608::output_data v; chip.opna.generate(&v);
                for(unsigned n=0;n<3;n++) parts[n]=v.data[n];
                native+=24;
            } else {
                ymfm::ym2203::output_data v; chip.opn.generate(&v);
                for(unsigned n=0;n<4;n++) parts[n]=v.data[n];
                held=(v.data[0]+v.data[1]+v.data[2]+v.data[3])/4;
                held=std::max(-32768,std::min(32767,held)); native+=12;
            }
        }
        while(pcm_time()==t) {
            if(used && *used<cap) { encode(out+*used*frame_bytes()); ++*used; }
            else frame();
            ++pcm_index; pcm_due=pcm_calc();
        }
    }
    now=end;
}
extern "C" sigma_ymfm *sigma_ymfm_create(uint32_t m,uint32_t c,uint32_t r,uint32_t f) {
    if((f!=1 && f!=2) || (m!=2203 && m!=2608) || !c || !r || c>100000000 || r>100000000) return nullptr;
    auto p=new(std::nothrow) sigma_ymfm(m,c,r,f);
    if(p && m==2608 && (!p->rom || !p->mem)) { delete p; return nullptr; }
    return p;
}
extern "C" void sigma_ymfm_destroy(sigma_ymfm *p) { delete p; }
extern "C" void sigma_ymfm_reset(sigma_ymfm *p) {
    // Reconstruct the device, not the host memories, to reset all ymfm phases.
    if(p->model==2608) {
        p->chip.opna.~ym2608();
    } else p->chip.opn.~ym2203();
    p->now=0; p->native=0; p->busy=0;
    p->pcm_index=1; p->pcm_due=p->pcm_calc(); p->head=p->queued=0;
    p->timers[0]=p->timers[1]=UINT64_MAX; p->irq=false;
    p->pins[0]=p->pins[1]=255; p->held=0; p->latch=0;
    std::fill(p->parts,p->parts+4,0);
    if(p->model==2608) {
        new(&p->chip.opna) ymfm::ym2608(*p);
        p->chip.opna.set_fidelity(ymfm::OPN_FIDELITY_MED); p->chip.opna.reset();
    } else {
        new(&p->chip.opn) ymfm::ym2203(*p);
        p->chip.opn.set_fidelity(ymfm::OPN_FIDELITY_MED); p->chip.opn.reset();
    }
}
extern "C" uint32_t sigma_ymfm_model(sigma_ymfm *p) { return p->model; }
extern "C" void sigma_ymfm_rom(sigma_ymfm *p,const uint8_t *data) {
    if(p->model==2608) { std::memcpy(p->rom,data,8192); p->rom_loaded=true; }
}
extern "C" uint32_t sigma_ymfm_frame_bytes(sigma_ymfm *p) { return uint32_t(p->frame_bytes()); }
extern "C" uint64_t sigma_ymfm_time(sigma_ymfm *p) { return p->now; }
extern "C" uint64_t sigma_ymfm_deadline(sigma_ymfm *p) { return std::min(p->timers[0],p->timers[1]); }
extern "C" void sigma_ymfm_state(sigma_ymfm *p,uint8_t *s,uint8_t *irq) {
    *s=p->status(); *irq=p->irq;
}
extern "C" int sigma_ymfm_bus(sigma_ymfm *p,uint64_t t,uint32_t port,uint32_t value,int read,uint8_t *result) {
    *result=0;
    if(t<p->now || t>INT64_MAX || port>p->max_port() || value>255) return 1;
    __uint128_t total=__uint128_t(t)*p->rate/p->clock;
    if(total-(p->pcm_index-1)>4096-p->queued) return 2;
    p->advance(t);
    if(read) *result=p->read(port); else p->write(port,uint8_t(value));
    return 0;
}
extern "C" int sigma_ymfm_input(sigma_ymfm *p,uint64_t t,uint32_t line,uint32_t value) {
    if(t<p->now || t>INT64_MAX || line>1 || value>255) return 1;
    __uint128_t total=__uint128_t(t)*p->rate/p->clock;
    if(total-(p->pcm_index-1)>4096-p->queued) return 2;
    p->advance(t); p->pins[line]=uint8_t(value);
    return 0;
}
extern "C" int sigma_ymfm_run(sigma_ymfm *p,const uint8_t *w,size_t n,uint64_t end,uint8_t *out,size_t cap,size_t *events,size_t *frames,uint64_t *reached) {
    *events=0; *frames=0; *reached=p->now;
    if(end<p->now || end>INT64_MAX || n>SIZE_MAX/32) return 1;
    uint64_t prev=p->now;
    for(size_t i=0;i<n;i++) {
        const uint8_t *e=w+i*32; uint64_t t=le(e);
        if(t<prev || t>end || le(e+8)>1 || le(e+16)>(le(e+8)==1 ? 1 : p->max_port()) || le(e+24)>255) return 1;
        prev=t;
    }
    auto drain=[&]() {
        while(p->queued && *frames<cap) {
            std::memcpy(out+*frames*p->frame_bytes(),p->fifo+p->head*p->frame_bytes(),p->frame_bytes());
            ++*frames; p->head=(p->head+1)%4096; --p->queued;
        }
    };
    drain();
    for(;;) {
        uint64_t t=std::min(std::min(p->native,p->pcm_time()),std::min(p->timers[0],p->timers[1]));
        if(*events<n) t=std::min(t,le(w+*events*32));
        if(t>end) { p->now=end; break; }
        // Reserve the entire tick, including multiple output frames when rate>clock.
        uint64_t due=t==p->pcm_time() ? uint64_t(__uint128_t(t)*p->rate/p->clock-(p->pcm_index-1)) : 0;
        if(__uint128_t(due)>__uint128_t(4096-p->queued)+(cap-*frames)) break;
        p->advance(t,out,cap,frames); drain();
        while(*events<n && le(w+*events*32)==t) {
            const uint8_t *e=w+*events*32;
            if(le(e+8)==1) p->pins[le(e+16)]=uint8_t(le(e+24));
            else p->write(uint32_t(le(e+16)),uint8_t(le(e+24)));
            ++*events;
        }
    }
    *reached=p->now; return 0;
}
