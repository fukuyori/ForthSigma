#!/bin/zsh
# usage: layout/build.sh variant(tree prefix) — baseline build via zig -femit-asm, reassembled by clang 21
# products: <variant>-lzig (zig's own binary), <variant>-lplain (clang, no padding), <variant>-ljcc (clang -mbranches-within-32B-boundaries)
here=${0:A:h}; top=${here:h}; v=$1 tree=$2; shift 2; extra=("$@")
export ZIG_GLOBAL_CACHE_DIR=$top/global-cache ZIG_LOCAL_CACHE_DIR=$top/cache-lay-$v
cd $top/$tree
taskset -c 0,1,3,4,5,6,7,9,10,11 zig build -Doptimize=fast -Dfast-loop=on -Dnative-code=l1 -Dnative-code-limit-mib=64 -Dcpu=baseline $extra --prefix $here/tmp-$v --verbose 2>&1 | grep -E 'build-exe .*--name sigma' | sed 's/^info(verbose): //;s/ --listen=-$//' > $here/cmd-$v.txt
cmd=$(cat $here/cmd-$v.txt)
pre=$(python3 -c "import shlex,sys;t=shlex.split(open(sys.argv[1]).read());print(shlex.join(t[:t.index('-fstrip')]))" $here/cmd-$v.txt)
# Emit the binary and the assembly in separate runs: when both are emitted at once, LLVM's second codegen pass sees IR the first one changed, and the assembly differs.
eval "taskset -c 0,1,3,4,5,6,7,9,10,11 $cmd -femit-bin=$here/$v-zig.bin" || exit 1
eval "taskset -c 0,1,3,4,5,6,7,9,10,11 $cmd -femit-asm=$here/$v.s -fno-emit-bin" || exit 1
for m in plain jcc; do
  f=(); [[ $m == jcc ]] && f=(-mbranches-within-32B-boundaries)
  /usr/bin/clang -c $f $here/$v.s -o $here/$v-$m.o || exit 1
  eval "$pre -fstrip -Ofast -target x86_64-native -mcpu baseline $here/$v-$m.o -lc -ffunction-sections -fdata-sections --gc-sections --name sigma -femit-bin=$here/$v-$m.bin" || exit 1
done
for m in zig plain jcc; do mkdir -p $top/$v-l$m/bin; cp $here/$v-$m.bin $top/$v-l$m/bin/sigma; cp -rL $top/base-baseline/bin/include $top/$v-l$m/bin/; done
echo "$v done"
