import sys; sys.argv=[sys.argv[0],sys.argv[1]]
src=open('.work/arduboy/1719/inject.py').read(); exec(src[:src.index("for names, victim in")])
for names,victim in ((['g.bin'],'g.bin'),(['fxdata.bin','fxsave.bin'],'fxdata.bin'),(['fxdata.bin','fxsave.bin'],'fxsave.bin')):
    d=W/victim.replace('.','_'); g=game(d,names); log=W/'strace'
    for calls,err,ks in (('openat','EACCES',range(1,7)),('statx,fstat,newfstatat,lseek','EIO',range(1,9)),('read,pread64,readv,preadv','retval=0',(1,)),('read,pread64,readv,preadv','EINTR',(1,))):
        for k in ks:
            act=err if '=' in err else 'error='+err
            rc,o=run(g,['strace','-f','-o',str(log),'-P',str(d/victim),'-e',f'trace={calls}','-e',f'inject={calls}:{act}:when={k}'])
            n=log.read_text().count('INJECTED')
            if n: print(victim,calls.split(',')[0],err,'call',k,'rc',rc,'|',short(o))
