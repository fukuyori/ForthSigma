import os,re,statistics,subprocess,sys
os.sched_setaffinity(0,{2}); S=sys.argv[1]
for n,c in [('literal',': R 0 10000000 0 DO 7 + LOOP ;'),('constant','7 CONSTANT K : R 0 10000000 0 DO K + LOOP ;'),('value','7 VALUE K : R 0 10000000 0 DO K + LOOP ;'),('direct call x4 ops',': W DUP XOR 1+ + ; : R 0 10000000 0 DO 5 W LOOP ;'),('same written out',': R 0 10000000 0 DO 5 DUP XOR 1+ + LOOP ;'),('var twice','VARIABLE V : R 0 V ! 10000000 0 DO V @ 3 + V ! V @ 1 XOR V ! LOOP V @ ;'),('var once','VARIABLE V : R 0 V ! 10000000 0 DO V @ 3 + 1 XOR V ! LOOP V @ ;')]:
    r=[int(re.search(r'us (\d+)',subprocess.run([S,'-e',c+' : T UTIME R DROP UTIME 2SWAP D- D>S ." us " . ; T BYE'],capture_output=True,text=True).stdout)[1]) for _ in range(5)]
    print(f'{statistics.median(r)/1000:8.1f} {n}')
