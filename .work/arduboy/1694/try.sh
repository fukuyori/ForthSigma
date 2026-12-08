#!/bin/zsh
# try.sh TOP MAXC : both games with the prototype
R=/home/fuk/source/zig/ForthSigma; cd $R; W=.work/arduboy/1694; A=emu/roms/ArduboyCollection; S=$R/.work/arduboy/sigma-fast/bin/sigma
run() { python3 $W/gen.py $2 $W/$1.txt $W/b$1.fs $3 $4; (cd $W/tree; $S -e "INCLUDE emu/arduboy/arduboy.fs REQUIRE-EXTENSION ALSO EXTENSION INCLUDE $W/base.fs INCLUDE $W/b$1.fs INCLUDE $W/run.fs S\" $2\" RUN10 BYE" 2>&1 | tail -2) }
run 1943 $A/Arcade/1943/1943.hex $TOP $MAXC; run bangi $A/Action/Bangi/Bangi.hex $TOP $MAXC
