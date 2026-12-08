/* Takes sound at real speed, 40 ms ahead, and writes it to the file SIGMA_PCM. */
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
static FILE *f; static double start, frames;
static double now(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec+t.tv_nsec/1e9;}
void *pa_simple_new(const char*a,const char*b,int c,const char*d,const char*e,const void*g,const void*h,const void*i,int*j){f=fopen(getenv("SIGMA_PCM"),"wb");start=now();frames=0;return f;}
int pa_simple_write(void*s,const void*p,size_t n,int*e){double w;fwrite(p,1,n,f);frames+=n/4;w=start+frames/48000-.04-now();
 if(w>0){struct timespec t={(time_t)w,(long)((w-(time_t)w)*1e9)};nanosleep(&t,0);}else if(w<-.04)start-=w;return 0;}
void pa_simple_free(void*s){fclose(f);}
