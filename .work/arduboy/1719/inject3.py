import sys; sys.argv=[sys.argv[0],sys.argv[1]]
src=open('.work/arduboy/1719/inject.py').read().replace('." LEAK="','." LAST=" AB@FX-MEM @ ?DUP IF 16777003 + C@ . THEN ." LEAK="'); exec(src[:src.index("for names, victim in")])
g=game(W/'z',['g.bin']); log=W/'strace'
for act in ('retval=0:when=1','retval=0:when=2','retval=0','retval=100:when=1'):
    rc,o=run(g,['strace','-f','-o',str(log),'-P',str(W/'z/g.bin'),'-e','trace=read,pread64,readv,preadv','-e','inject=read,pread64,readv,preadv:'+act]); print(act,short(o)); print(log.read_text()[:500])
