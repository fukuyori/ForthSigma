from pathlib import Path
root=Path('emu/arduboy')
def put(name,s): (root/name).write_text(s,encoding='utf-8',newline='\n')
s=r'''\ Original CPU from the normative spec. Generated handlers have no locals.
\ Regenerate with python emu/arduboy/tools/generate-cpu.py.
\ キャッシュ行と実行用オペランドは先頭9セルが同じ配置。行末に命令語と事前計算した NEXT を保持する。
CREATE AB@CPU-OPERANDS 9 CELLS ALLOT
AB@CPU-OPERANDS CONSTANT AB@CPU-XT
AB@CPU-OPERANDS 1 CELLS + CONSTANT AB@CPU-D
AB@CPU-OPERANDS 2 CELLS + CONSTANT AB@CPU-R
AB@CPU-OPERANDS 3 CELLS + CONSTANT AB@CPU-K
AB@CPU-OPERANDS 4 CELLS + CONSTANT AB@CPU-Q
AB@CPU-OPERANDS 5 CELLS + CONSTANT AB@CPU-COST
AB@CPU-OPERANDS 6 CELLS + CONSTANT AB@CPU-LENGTH
AB@CPU-OPERANDS 7 CELLS + CONSTANT AB@CPU-FLOW
AB@CPU-OPERANDS 8 CELLS + CONSTANT AB@CPU-TARGET
VARIABLE AB@CPU-A VARIABLE AB@CPU-B VARIABLE AB@CPU-RESULT
VARIABLE AB@CPU-NEXT
VARIABLE AB@CPU-W VARIABLE AB@CPU-PTR
VARIABLE AB@CPU-OLD VARIABLE AB@CPU-V VARIABLE AB@CPU-C VARIABLE AB@CPU-H
VARIABLE AB@CPU-N VARIABLE AB@CPU-F VARIABLE AB@CPU-MASK
VARIABLE AB@CPU-SAVED-Z VARIABLE AB@CPU-IRQ-INDEX VARIABLE AB@CPU-BEGIN
CREATE AB@CPU-CACHE 16384 10 * CELLS ALLOT
: AB@CPU-INVALIDATE AB@CPU-CACHE 16384 10 * CELLS ERASE ;
' AB@CPU-INVALIDATE AB@STATE-CACHE-XT ! AB@CPU-INVALIDATE
: AB@CPU-PAIR@ DUP AB@BUS-RAW@ SWAP 1+ AB@BUS-RAW@ 8 LSHIFT OR ;
: AB@CPU-PAIR! >R DUP 255 AND R@ AB@BUS-RAW! 8 RSHIFT R> 1+ AB@BUS-RAW! ;
: AB@CPU-SIGN ( n bits -- signed ) 1 SWAP 1- LSHIFT TUCK XOR SWAP - ;
: AB@CPU-GOTO AB@BUS-PC AB@CPU-NEXT ! ;
: AB@CPU-NZVS ( result v -- bits )
 OVER AB@CPU-RESULT ! DUP 3 LSHIFT >R
 OVER 7 RSHIFT 1 AND TUCK XOR 4 LSHIFT SWAP 2 LSHIFT OR
 SWAP 0= 2 AND OR R> OR ;
: AB@CPU-FLAGS ( result v c h mask -- )
 >R 5 LSHIFT OR >R AB@CPU-NZVS R> OR
 R> DUP >R AND AB-SREG@ R> INVERT AND OR AB@STATE-SREG! ;
\ 固定マスク版も NZVS による RESULT 更新を共有する。
: AB@CPU-FLAGS-30 ( result v c h -- )
 5 LSHIFT OR >R AB@CPU-NZVS R> OR 30 AND AB-SREG@ 225 AND OR AB@STATE-SREG! ;
: AB@CPU-FLAGS-31 ( result v c h -- )
 5 LSHIFT OR >R AB@CPU-NZVS R> OR 31 AND AB-SREG@ 224 AND OR AB@STATE-SREG! ;
: AB@CPU-FLAGS-63 ( result v c h -- )
 5 LSHIFT OR >R AB@CPU-NZVS R> OR 63 AND AB-SREG@ 192 AND OR AB@STATE-SREG! ;
: AB@CPU-ADD-F
 AB@CPU-RESULT @
 AB@CPU-A @ AB@CPU-B @ XOR INVERT AB@CPU-A @ AB@CPU-RESULT @ XOR AND 7 RSHIFT 1 AND
 AB@CPU-A @ AB@CPU-B @ AND AB@CPU-A @ AB@CPU-B @ OR AB@CPU-RESULT @ INVERT AND OR
 DUP 7 RSHIFT 1 AND SWAP 3 RSHIFT 1 AND AB@CPU-FLAGS-63 ;
: AB@CPU-SUB-F
 AB@CPU-RESULT @
 AB@CPU-A @ AB@CPU-B @ XOR AB@CPU-A @ AB@CPU-RESULT @ XOR AND 7 RSHIFT 1 AND
 AB@CPU-A @ INVERT AB@CPU-B @ AND
 AB@CPU-A @ INVERT AB@CPU-B @ OR AB@CPU-RESULT @ AND OR
 DUP 7 RSHIFT 1 AND SWAP 3 RSHIFT 1 AND AB@CPU-FLAGS-63 ;
: AB@CPU-LOGIC AB@CPU-RESULT @ 0 0 0 AB@CPU-FLAGS-30 ;
: AB@CPU-READ-DR AB@CPU-D @ AB@BUS-RAW@ AB@CPU-A ! AB@CPU-R @ AB@BUS-RAW@ AB@CPU-B ! ;
: AB@CPU-READ-DK AB@CPU-D @ AB@BUS-RAW@ AB@CPU-A ! AB@CPU-K @ AB@CPU-B ! ;
: AB@CPU-WRITE AB@CPU-RESULT @ AB@CPU-D @ AB@BUS-RAW! ;
: AB@CPU-STACK-PUSH? ( count -- )
 AB-SP@ DUP 256 < OVER 2816 >= OR IF -4303 AB@BUS-FAIL THEN
 SWAP - 255 < IF -4303 AB@BUS-FAIL THEN ;
: AB@CPU-STACK-POP? ( count -- )
 AB-SP@ DUP 255 < OVER 2815 >= OR IF -4303 AB@BUS-FAIL THEN
 + 2815 > IF -4303 AB@BUS-FAIL THEN ;
: AB@CPU-PUSH AB-SP@ AB@BUS-RAW! AB-SP@ 1- AB@STATE-SP! ;
: AB@CPU-POP AB-SP@ 1+ DUP AB@STATE-SP! AB@BUS-RAW@ ;
: AB@CPU-PUSH-PC AB@CPU-NEXT @ DUP 255 AND AB@CPU-PUSH 8 RSHIFT AB@CPU-PUSH ;
: AB@CPU-PEEK-PC AB-SP@ 1+ AB@BUS-RAW@ 8 LSHIFT AB-SP@ 2 + AB@BUS-RAW@ OR AB@BUS-PC ;
: AB@CPU-LONG? ( word -- flag )
 DUP 65038 AND 37900 = OVER 65038 AND 37902 = OR
 OVER 65039 AND 36864 = OR SWAP 65039 AND 37376 = OR ;
: AB@CPU-SKIP
 AB@CPU-NEXT @ AB@BUS-FETCH AB@CPU-LONG? IF 2 ELSE 1 THEN
 DUP AB@CPU-COST +! AB@CPU-NEXT @ + AB@CPU-GOTO ;
: AB@CPU-UNSUPPORTED -4302 AB@BUS-FAIL ;
: AB@CPU-NOP ;
: AB@CPU-BREAK -4305 AB@BUS-FAIL ;
: AB@CPU-SLEEP 83 AB@BUS-RAW@ DUP 1 AND IF 14 AND IF -4304 AB@BUS-FAIL THEN
 TRUE AB@STATE-SLEEP ! ELSE DROP THEN ;
: AB@CPU-LDI AB@CPU-K @ AB@CPU-D @ AB@BUS-RAW! ;
: AB@CPU-MOV AB@CPU-R @ AB@BUS-RAW@ AB@CPU-D @ AB@BUS-RAW! ;
: AB@CPU-MOVW AB@CPU-R @ 2 * AB@CPU-PAIR@ AB@CPU-D @ 2 * AB@CPU-PAIR! ;
: AB@CPU-PUSH 1 AB@CPU-STACK-PUSH? AB@CPU-D @ AB@BUS-RAW@ AB@CPU-PUSH ;
'''
# Rename byte stack helper to avoid opcode handler name collision.
s=s.replace(': AB@CPU-PUSH AB-SP@', ': AB@CPU-PUSH-BYTE AB-SP@').replace('AB@CPU-NEXT @ DUP 255 AND AB@CPU-PUSH 8 RSHIFT AB@CPU-PUSH','AB@CPU-NEXT @ DUP 255 AND AB@CPU-PUSH-BYTE 8 RSHIFT AB@CPU-PUSH-BYTE').replace('AB@CPU-D @ AB@BUS-RAW@ AB@CPU-PUSH ;','AB@CPU-D @ AB@BUS-RAW@ AB@CPU-PUSH-BYTE ;')
s+='''
: AB@CPU-POP-D 1 AB@CPU-STACK-POP? AB@CPU-POP AB@CPU-D @ AB@BUS-RAW! ;
: AB@CPU-IN AB@CPU-K @ AB-DATA@ AB@CPU-D @ AB@BUS-RAW! ;
: AB@CPU-OUT AB@CPU-D @ AB@BUS-RAW@ AB@CPU-K @ AB-DATA! ;
: AB@CPU-LDS AB@CPU-TARGET @ AB-DATA@ AB@CPU-D @ AB@BUS-RAW! ;
: AB@CPU-STS AB@CPU-D @ AB@BUS-RAW@ AB@CPU-TARGET @ AB-DATA! ;
: AB@CPU-OVERLAP? AB@CPU-D @ AB@CPU-PTR @ = AB@CPU-D @ AB@CPU-PTR @ 1+ = OR
 IF -4303 AB@BUS-FAIL THEN ;
: AB@CPU-LOAD AB@CPU-A @ AB-DATA@ AB@CPU-D @ AB@BUS-RAW! ;
: AB@CPU-STORE AB@CPU-D @ AB@BUS-RAW@ AB@CPU-A @ AB-DATA! ;
: AB@CPU-LPM0 30 AB@CPU-PAIR@ AB@BUS-FLASH@ 0 AB@BUS-RAW! ;
: AB@CPU-LPM 30 AB@CPU-PAIR@ AB@BUS-FLASH@ AB@CPU-D @ AB@BUS-RAW! ;
: AB@CPU-LPM-POST 30 AB@CPU-PTR ! AB@CPU-OVERLAP? AB@CPU-LPM
 30 AB@CPU-PAIR@ 1+ 65535 AND 30 AB@CPU-PAIR! ;
: AB@CPU-CPSE AB@CPU-READ-DR AB@CPU-A @ AB@CPU-B @ = IF AB@CPU-SKIP THEN ;
: AB@CPU-RJMP AB@CPU-NEXT @ AB@CPU-K @ + AB@CPU-GOTO ;
: AB@CPU-RCALL 2 AB@CPU-STACK-PUSH? AB@CPU-NEXT @ AB@CPU-K @ + AB@BUS-PC DROP
 AB@CPU-PUSH-PC AB@CPU-RJMP ;
: AB@CPU-JMP AB@CPU-TARGET @ AB@CPU-GOTO ;
: AB@CPU-CALL 2 AB@CPU-STACK-PUSH? AB@CPU-TARGET @ AB@BUS-PC DROP AB@CPU-PUSH-PC AB@CPU-JMP ;
: AB@CPU-IJMP 30 AB@CPU-PAIR@ AB@CPU-GOTO ;
: AB@CPU-ICALL 2 AB@CPU-STACK-PUSH? 30 AB@CPU-PAIR@ AB@BUS-PC DROP AB@CPU-PUSH-PC AB@CPU-IJMP ;
: AB@CPU-RET 2 AB@CPU-STACK-POP? AB@CPU-PEEK-PC AB@CPU-GOTO AB-SP@ 2 + AB@STATE-SP! ;
: AB@CPU-RETI AB@CPU-RET AB-SREG@ 128 OR AB@STATE-SREG! 1 AB@STATE-DELAY ! ;
: AB@CPU-BSET AB-SREG@ 1 AB@CPU-K @ LSHIFT OR AB@STATE-SREG!
 AB@CPU-K @ 7 = IF 1 AB@STATE-DELAY ! THEN ;
: AB@CPU-BCLR AB-SREG@ 1 AB@CPU-K @ LSHIFT INVERT AND AB@STATE-SREG!
 AB@CPU-K @ 7 = IF 0 AB@STATE-DELAY ! THEN ;
: AB@CPU-BST AB-SREG@ 191 AND AB@CPU-D @ AB@BUS-RAW@ AB@CPU-K @ RSHIFT 1 AND 6 LSHIFT OR AB@STATE-SREG! ;
: AB@CPU-BLD AB@CPU-D @ AB@BUS-RAW@ 1 AB@CPU-K @ LSHIFT INVERT AND
 AB-SREG@ 6 RSHIFT 1 AND AB@CPU-K @ LSHIFT OR AB@CPU-D @ AB@BUS-RAW! ;
'''
rows=[]
def row(name,mask,value,cost=1,kind='normal',prep=''):
 rows.append((name,mask,value,cost,kind,prep))
for name,val,carry,sub,cmp,chain in [('ADD',0xc00,False,False,False,False),('ADC',0x1c00,True,False,False,False),('SUB',0x1800,False,True,False,False),('SBC',0x800,True,True,False,True),('CP',0x1400,False,True,True,False),('CPC',0x400,True,True,True,True),('SUBI',0x5000,False,True,False,False),('SBCI',0x4000,True,True,False,True),('CPI',0x3000,False,True,True,False)]:
 imm=name.endswith('I'); row(name,0xf000 if imm else 0xfc00,val,prep='imm' if imm else '')
 s+=f': AB@CPU-{name} '+('AB@CPU-READ-DK ' if imm else 'AB@CPU-READ-DR ')
 if chain:s+='AB-SREG@ 2 AND AB@CPU-SAVED-Z ! '
 s+='AB@CPU-A @ AB@CPU-B @ '+('- ' if sub else '+ ')
 if carry:s+='AB-SREG@ 1 AND '+('- ' if sub else '+ ')
 s+='255 AND AB@CPU-RESULT ! '+('AB@CPU-SUB-F ' if sub else 'AB@CPU-ADD-F ')
 if chain:s+='AB-SREG@ 253 AND AB-SREG@ AB@CPU-SAVED-Z @ AND 2 AND OR AB@STATE-SREG! '
 if not cmp:s+='AB@CPU-WRITE '
 s+=';\n'
for name,val,expr,imm in [('AND',0x2000,'AND',False),('ANDI',0x7000,'AND',True),('OR',0x2800,'OR',False),('ORI',0x6000,'OR',True),('EOR',0x2400,'XOR',False)]:
 row(name,0xf000 if imm else 0xfc00,val,prep='imm' if imm else '')
 s+=f': AB@CPU-{name} ( -- ) AB@CPU-D @ AB@BUS-RAW@ '+('AB@CPU-K @ ' if imm else 'AB@CPU-R @ AB@BUS-RAW@ ')+f'{expr} DUP 0 0 0 AB@CPU-FLAGS-30 AB@CPU-D @ AB@BUS-RAW! ;\n'
for name,val,expr,flags in [
 ('COM',0x9400,'255 XOR','AB@CPU-RESULT @ 0 1 0 AB@CPU-FLAGS-31'),
 ('NEG',0x9401,'NEGATE 255 AND','AB@CPU-RESULT @ AB@CPU-A @ 128 = 1 AND AB@CPU-RESULT @ 0<> 1 AND AB@CPU-A @ AB@CPU-RESULT @ OR 3 RSHIFT 1 AND AB@CPU-FLAGS-63'),
 ('INC',0x9403,'1+ 255 AND','AB@CPU-RESULT @ AB@CPU-A @ 127 = 1 AND 0 0 AB@CPU-FLAGS-30'),
 ('DEC',0x940a,'1- 255 AND','AB@CPU-RESULT @ AB@CPU-A @ 128 = 1 AND 0 0 AB@CPU-FLAGS-30'),
 ('SWAP',0x9402,'DUP 4 LSHIFT SWAP 4 RSHIFT OR 255 AND',''),
 ('LSR',0x9406,'1 RSHIFT','shift'),('ASR',0x9405,'DUP 128 AND SWAP 1 RSHIFT OR','shift'),
 ('ROR',0x9407,'1 RSHIFT AB-SREG@ 1 AND 7 LSHIFT OR','shift')]:
 row(name,0xfe0f,val)
 if flags=='shift':flags='AB@CPU-A @ 1 AND AB@CPU-C ! AB@CPU-RESULT @ DUP 7 RSHIFT AB@CPU-C @ XOR AB@CPU-C @ 0 AB@CPU-FLAGS-31'
 s+=f': AB@CPU-{name} AB@CPU-D @ AB@BUS-RAW@ DUP AB@CPU-A ! {expr} AB@CPU-RESULT ! {flags} AB@CPU-WRITE ;\n'
for name,val,sub in [('ADIW',0x9600,False),('SBIW',0x9700,True)]:
 row(name,0xff00,val,2,prep='wordimm')
 v='AB@CPU-A @ AB@CPU-RESULT @ INVERT AND' if sub else 'AB@CPU-A @ INVERT AB@CPU-RESULT @ AND'
 c='AB@CPU-A @ INVERT AB@CPU-RESULT @ AND' if sub else 'AB@CPU-A @ AB@CPU-RESULT @ INVERT AND'
 # FLAGS expects bit7 N; supply high byte but overwrite Z for whole word.
 s+=f''': AB@CPU-{name} AB@CPU-D @ AB@CPU-PAIR@ AB@CPU-A !
 AB@CPU-A @ AB@CPU-K @ {'-' if sub else '+'} 65535 AND AB@CPU-OLD !
 AB@CPU-OLD @ AB@CPU-RESULT !
 AB@CPU-RESULT @ 8 RSHIFT {v} 15 RSHIFT 1 AND {c} 15 RSHIFT 1 AND 0 AB@CPU-FLAGS-31
 AB-SREG@ 253 AND AB@CPU-OLD @ 0= 2 AND OR AB@STATE-SREG!
 AB@CPU-OLD @ AB@CPU-D @ AB@CPU-PAIR! ;
'''
for name,mask,val,sd,sr,frac,prep in [('MUL',0xfc00,0x9c00,0,0,0,''),('MULS',0xff00,0x200,1,1,0,'muls'),('MULSU',0xff88,0x300,1,0,0,'fmul'),('FMUL',0xff88,0x308,0,0,1,'fmul'),('FMULS',0xff88,0x380,1,1,1,'fmul'),('FMULSU',0xff88,0x388,1,0,1,'fmul')]:
 row(name,mask,val,2,prep=prep)
 s+=f': AB@CPU-{name} AB@CPU-D @ AB@BUS-RAW@ '+('8 AB@CPU-SIGN ' if sd else '')+'AB@CPU-R @ AB@BUS-RAW@ '+('8 AB@CPU-SIGN ' if sr else '')+'* 65535 AND DUP 15 RSHIFT AB@CPU-C ! '+('2 * 65535 AND ' if frac else '')+'DUP 0 AB@CPU-PAIR! 0= 2 AND AB@CPU-C @ OR AB-SREG@ 252 AND OR AB@STATE-SREG! ;\n'
# Pointer forms; predecode pointer, signed update, displacement into K/Q.
for ptr,reg in [('X',26),('Y',28),('Z',30)]:
 for store in [False,True]:
  for form in ['plain','post','pre']:
   if ptr=='X': val=0x900c+{'plain':0,'post':1,'pre':2}[form];mask=0xfe0f
   elif form=='plain': val=0x8008 if ptr=='Y' else 0x8000;mask=0xd208
   else: val=(0x9009 if ptr=='Y' else 0x9001)+(form=='pre');mask=0xfe0f
   if store:val+=0x200
   name=('ST' if store else 'LD')+'-'+ptr+'-'+form
   row(name,mask,val,2,prep='q' if form=='plain' and ptr!='X' else '')
   s+=f': AB@CPU-{name} {reg} AB@CPU-PTR ! '
   if form!='plain':s+='AB@CPU-OVERLAP? '
   s+=f'{reg} AB@CPU-PAIR@ '
   if form=='pre':s+='1- 65535 AND '
   if form=='plain' and ptr!='X':s+='AB@CPU-Q @ + 65535 AND '
   s+='AB@CPU-A ! '+('AB@CPU-STORE ' if store else 'AB@CPU-LOAD ')
   if form!='plain':s+=f'AB@CPU-A @ '+('1+ 65535 AND ' if form=='post' else '')+f'{reg} AB@CPU-PAIR! '
   s+=';\n'
for name,val,sense in [('BRBS',0xf000,False),('BRBC',0xf400,True)]:
 row(name,0xfc00,val,kind='flow',prep='branch')
 s+=f': AB@CPU-{name} AB-SREG@ 1 AB@CPU-R @ LSHIFT AND 0<> '+('0= ' if sense else '')+'IF AB@CPU-NEXT @ AB@CPU-K @ + AB@CPU-GOTO 2 AB@CPU-COST ! ELSE AB@CPU-NEXT @ AB@BUS-PC DROP THEN ;\n'
for name,val,sense,io in [('SBRC',0xfc00,False,False),('SBRS',0xfe00,True,False),('SBIC',0x9900,False,True),('SBIS',0x9b00,True,True)]:
 row(name,0xff00 if io else 0xfe08,val,kind='flow',prep='bitio' if io else 'bit')
 s+=f': AB@CPU-{name} '+('AB@CPU-R @ AB-DATA@ ' if io else 'AB@CPU-D @ AB@BUS-RAW@ ')+'1 AB@CPU-K @ LSHIFT AND '+('0<> ' if sense else '0= ')+'IF AB@CPU-SKIP ELSE AB@CPU-NEXT @ AB@BUS-PC DROP THEN ;\n'
for name,val,setbit in [('SBI',0x9a00,True),('CBI',0x9800,False)]:
 row(name,0xff00,val,2,prep='bitio')
 s+=f': AB@CPU-{name} AB@CPU-R @ AB-DATA@ 1 AB@CPU-K @ LSHIFT '+('OR ' if setbit else 'INVERT AND ')+'AB@CPU-R @ AB-DATA! ;\n'
for name,mask,val,cost,kind,prep in [
 ('NOP',0xffff,0,1,'normal',''),('MOV',0xfc00,0x2c00,1,'normal',''),('MOVW',0xff00,0x100,1,'normal','movw'),('LDI',0xf000,0xe000,1,'normal','imm'),
 ('LDS',0xfe0f,0x9000,2,'long',''),('STS',0xfe0f,0x9200,2,'long',''),('PUSH',0xfe0f,0x920f,2,'normal',''),('POP-D',0xfe0f,0x900f,2,'normal',''),
 ('IN',0xf800,0xb000,1,'normal','io'),('OUT',0xf800,0xb800,1,'normal','io'),('LPM0',0xffff,0x95c8,3,'normal',''),('LPM',0xfe0f,0x9004,3,'normal',''),('LPM-POST',0xfe0f,0x9005,3,'normal',''),
 ('BST',0xfe08,0xfa00,1,'normal','bit'),('BLD',0xfe08,0xf800,1,'normal','bit'),('CPSE',0xfc00,0x1000,1,'flow',''),
 ('RJMP',0xf000,0xc000,2,'flow','rel'),('RCALL',0xf000,0xd000,3,'flow','rel'),('JMP',0xfe0e,0x940c,3,'longflow',''),('CALL',0xfe0e,0x940e,4,'longflow',''),
 ('IJMP',0xffff,0x9409,2,'flow',''),('ICALL',0xffff,0x9509,3,'flow',''),('RET',0xffff,0x9508,4,'flow',''),('RETI',0xffff,0x9518,4,'flow',''),
 ('BSET',0xff8f,0x9408,1,'normal','sreg'),('BCLR',0xff8f,0x9488,1,'normal','sreg'),('SLEEP',0xffff,0x9588,1,'normal',''),('NOP',0xffff,0x95a8,1,'normal',''),
 ('BREAK',0xffff,0x9598,0,'flow',''),('UNSUPPORTED',0xffff,0x95e8,0,'flow',''),('UNSUPPORTED',0xffff,0x95f8,0,'flow','')]:row(name,mask,val,cost,kind,prep)
# Masks checked only on cache misses. Long first, then exact, then others.
rows.sort(key=lambda r: (0 if r[4].startswith('long') else 1 if r[1]==0xffff else 2))
s+='''

: AB@CPU-CLASSIFY ( opcode -- )
 AB@CPU-W ! 1 AB@CPU-LENGTH ! 0 AB@CPU-FLOW !
 AB@CPU-W @ 4 RSHIFT 31 AND AB@CPU-D !
 AB@CPU-W @ 15 AND AB@CPU-W @ 5 RSHIFT 16 AND OR AB@CPU-R !
 0 AB@CPU-K ! 0 AB@CPU-Q ! 0 AB@CPU-TARGET !
'''
preps={
'imm':'AB@CPU-W @ 4 RSHIFT 15 AND 16 + AB@CPU-D ! AB@CPU-W @ 15 AND AB@CPU-W @ 4 RSHIFT 240 AND OR AB@CPU-K !',
'wordimm':'AB@CPU-W @ 4 RSHIFT 3 AND 2 * 24 + AB@CPU-D ! AB@CPU-W @ 15 AND AB@CPU-W @ 2 RSHIFT 48 AND OR AB@CPU-K !',
'movw':'AB@CPU-W @ 4 RSHIFT 15 AND AB@CPU-D ! AB@CPU-W @ 15 AND AB@CPU-R !',
'muls':'AB@CPU-W @ 4 RSHIFT 15 AND 16 + AB@CPU-D ! AB@CPU-W @ 15 AND 16 + AB@CPU-R !',
'fmul':'AB@CPU-W @ 4 RSHIFT 7 AND 16 + AB@CPU-D ! AB@CPU-W @ 7 AND 16 + AB@CPU-R !',
'q':'AB@CPU-W @ 7 AND AB@CPU-W @ 7 RSHIFT 24 AND OR AB@CPU-W @ 8 RSHIFT 32 AND OR AB@CPU-Q !',
'io':'AB@CPU-W @ 15 AND AB@CPU-W @ 5 RSHIFT 48 AND OR 32 + AB@CPU-K !',
'bitio':'AB@CPU-W @ 3 RSHIFT 31 AND 32 + AB@CPU-R ! AB@CPU-W @ 7 AND AB@CPU-K !',
'bit':'AB@CPU-W @ 7 AND AB@CPU-K !',
'sreg':'AB@CPU-W @ 4 RSHIFT 7 AND AB@CPU-K !',
'rel':'AB@CPU-W @ 4095 AND 12 AB@CPU-SIGN AB@CPU-K !',
'branch':'AB@CPU-W @ 7 AND AB@CPU-R ! AB@CPU-W @ 3 RSHIFT 127 AND 7 AB@CPU-SIGN AB@CPU-K !'}
for name,mask,val,cost,kind,prep in rows:
 s+=f' AB@CPU-W @ {mask} AND {val} = IF {cost} AB@CPU-COST ! '
 if kind.startswith('long'):s+='2 AB@CPU-LENGTH ! '
 if kind in ['flow','longflow']:s+='1 AB@CPU-FLOW ! '
 s+=preps.get(prep,'')+f" ['] AB@CPU-{name} AB@CPU-XT ! EXIT THEN\n"
s+=" 0 AB@CPU-COST ! 1 AB@CPU-FLOW ! ['] AB@CPU-UNSUPPORTED AB@CPU-XT ! ;\n"
s+='''
VARIABLE AB@CPU-SLOT
: AB@CPU-SAVE ( n field -- ) CELLS AB@CPU-SLOT @ + ! ;
: AB@CPU-GET ( field -- n ) CELLS AB@CPU-SLOT @ + @ ;
: AB@CPU-DECODE ( -- )
 AB@STATE-PC @ DUP AB@STATE-START ! AB@BUS-PC
 DUP 10 * CELLS AB@CPU-CACHE +
 DUP @ IF
 NIP DUP 9 CELLS + @ AB@STATE-OPCODE !
 AB@BUS-TRACE-ENABLED @ IF 0 AB@BUS-TRACE! THEN
 DUP AB@CPU-OPERANDS 9 CELLS MOVE
 ELSE SWAP AB@BUS-FETCH DUP AB@STATE-OPCODE ! OVER 9 CELLS + !
 AB@BUS-TRACE-ENABLED @ IF 0 AB@BUS-TRACE! THEN
 AB@STATE-OPCODE @ AB@CPU-CLASSIFY
 AB@CPU-LENGTH @ 2 = IF AB@STATE-PC @ 1+ AB@BUS-FETCH AB@CPU-TARGET !
 AB@STATE-OPCODE @ 65038 AND DUP 37900 = SWAP 37902 = OR IF
 AB@STATE-OPCODE @ DUP 3 RSHIFT 62 AND SWAP 1 AND OR 16 LSHIFT
 AB@CPU-TARGET @ OR AB@CPU-TARGET ! THEN THEN
 AB@CPU-XT @ OVER ! AB@CPU-D @ OVER 1 CELLS + ! AB@CPU-R @ OVER 2 CELLS + !
 AB@CPU-K @ OVER 3 CELLS + ! AB@CPU-Q @ OVER 4 CELLS + ! AB@CPU-COST @ OVER 5 CELLS + !
 AB@CPU-LENGTH @ OVER 6 CELLS + ! AB@CPU-FLOW @ OVER 7 CELLS + ! AB@CPU-TARGET @ OVER 8 CELLS + ! THEN
 DROP AB@STATE-PC @ AB@CPU-LENGTH @ + AB@CPU-NEXT !
 AB@CPU-FLOW @ 0= IF AB@CPU-NEXT @ AB@BUS-PC DROP THEN ;
: AB@CPU-PENDING ( -- index|-1 )
 AB@STATE-PENDING @ DUP 0= IF DROP -1 EXIT THEN
 \\ Sources 18/19 (Timer1/3 CAPT, vectors 0020/003E) come first / right after source 9 (003C).
 DUP 786432 AND IF DUP 262144 AND IF DROP 18 EXIT THEN
 DUP 1023 AND 0= IF DROP 19 EXIT THEN THEN
 0 SWAP
 DUP 65535 AND 0= IF 16 RSHIFT SWAP 16 + SWAP THEN
 DUP 255 AND 0= IF 8 RSHIFT SWAP 8 + SWAP THEN
 DUP 15 AND 0= IF 4 RSHIFT SWAP 4 + SWAP THEN
 DUP 3 AND 0= IF 2 RSHIFT SWAP 2 + SWAP THEN
 1 AND 0= IF 1+ THEN ;
: AB@CPU-IRQ ( -- )
 AB@STATE-DELAY @ IF -1 AB@STATE-DELAY +! EXIT THEN
 AB@STATE-PENDING @ 0= IF EXIT THEN
 AB-SREG@ 128 AND 0= IF EXIT THEN AB@CPU-PENDING DUP 0< IF DROP EXIT THEN AB@CPU-IRQ-INDEX !
 2 AB@CPU-STACK-PUSH? AB-PC@ AB@CPU-NEXT ! AB@CPU-PUSH-PC
 0 AB@CPU-IRQ-INDEX @ AB@FLAG!
 AB@CPU-IRQ-INDEX @ AB@STATE-ACK-XT @ EXECUTE AB-SREG@ 127 AND AB@STATE-SREG!
 AB@STATE-VECTORS AB@CPU-IRQ-INDEX @ CELLS + @ AB@STATE-PC !
 AB@STATE-SLEEP @ IF 0 AB@STATE-SLEEP ! 4 AB@BUS-TICK THEN 4 AB@BUS-TICK ;
: AB@CPU-SLEEP-STEP
 AB@CPU-IRQ AB@STATE-SLEEP @ 0= IF EXIT THEN
 AB@STATE-NEXT-XT @ EXECUTE DUP 0< IF DROP EXIT THEN
 AB-CYCLES@ - DUP 0< IF DROP -4300 AB@BUS-FAIL THEN AB@BUS-TICK AB@CPU-IRQ ;
\\ BEGIN は STEP の戻り値用。RUN は外側ですでに awake を確認している。
: AB@CPU-INSTRUCTION ( -- )
 AB@CPU-DECODE AB@CPU-XT @ EXECUTE
 \\ flow=0 の NEXT は DECODE で副作用の前に検査済み。
 AB@CPU-NEXT @ AB@CPU-FLOW @ IF AB@BUS-PC THEN AB@STATE-PC ! \\ 分類済みコストは非負。汎用 tick の再検査を省き、既存フックを呼ぶ。
 AB@CPU-COST @ AB@STATE-CYCLE +! AB@BUS-TICK-XT @ EXECUTE AB@CPU-IRQ ;
: AB@CPU-AWAKE ( -- )
 AB@STATE-STOP @ ?DUP IF THROW THEN
 0 AB@BUS-PHASE ! 0 AB@LOAD-LINE ! AB@CPU-INSTRUCTION ;
: AB@CPU-EXECUTE ( -- )
 AB@STATE-STOP @ ?DUP IF THROW THEN
 0 AB@BUS-PHASE ! 0 AB@LOAD-LINE !
 AB@STATE-SLEEP @ IF AB@CPU-SLEEP-STEP ELSE AB@CPU-INSTRUCTION THEN ;
: AB@CPU-ONE ( -- cycles )
 AB@STATE-STOP @ ?DUP IF THROW THEN
 AB@STATE-CYCLE @ AB@CPU-BEGIN ! AB@CPU-EXECUTE AB@STATE-CYCLE @ AB@CPU-BEGIN @ - ;
: AB@CPU-ERROR ( error -- )
 ?DUP IF AB@STATE-STOP @ 0= IF DUP AB@STATE-STOP ! DUP AB@BUS-DIAG THEN THROW THEN ;
: AB@CPU-STEP ( -- cycles ) ['] AB@CPU-ONE CATCH AB@CPU-ERROR ;
: AB-STEP ( -- cycles ) AB@CPU-STEP AB@BUS-SYNC ;
VARIABLE AB@CPU-LIMIT VARIABLE AB@CPU-RUN-START
: AB@CPU-RUN-AWAKE ( -- )
 BEGIN AB@STATE-CYCLE @ AB@CPU-LIMIT @ < AB@STATE-SLEEP @ 0= AND WHILE
 AB@CPU-AWAKE REPEAT ;
: AB-RUN-CYCLES ( budget -- actual )
 DUP 0< IF DROP -4300 AB@BUS-FAIL THEN AB-CYCLES@ DUP AB@CPU-RUN-START ! + AB@CPU-LIMIT !
 BEGIN AB-CYCLES@ AB@CPU-LIMIT @ < WHILE
 AB@STATE-SLEEP @ IF
 AB@CPU-IRQ AB@STATE-SLEEP @ IF
 AB-CYCLES@ 4096 + AB@CPU-LIMIT @ MIN
 AB@STATE-NEXT-XT @ EXECUTE DUP 0< IF DROP ELSE MIN THEN
 AB-CYCLES@ - AB@BUS-TICK AB@CPU-IRQ THEN
 ELSE ['] AB@CPU-RUN-AWAKE CATCH AB@CPU-ERROR THEN REPEAT AB@BUS-SYNC AB-CYCLES@ AB@CPU-RUN-START @ - ;
'''
import re
def wrappers(s):
 # Token replacement only, never execution tokens or public definitions.
 for w,v in [('AB-PC@','AB@STATE-PC @'),('AB-CYCLES@','AB@STATE-CYCLE @'),('AB-SREG@','AB@STATE-DATA 95 + C@'),('AB@BUS-RAW@','AB@STATE-DATA + C@')]:
  s=re.sub(r"(?<!\S)"+re.escape(w)+r"(?!\S)",lambda m: m[0] if re.search(r"(?:\['\]|'|:)\s+$", s[:m.start()]) else v,s)
 return s


# RUN の展開も共通の語本体から生成し、STEP と処理順をそろえる。
def body(text, name):
 return re.search(r': '+re.escape(name)+r' \( -- \)\n(.*?) ;', text, re.S)[1]

def specialize(text, *, pc=True, fold=True, next_row=True, irq=True):
 if next_row:
  # flow=0 の NEXT が範囲外なら XT を消し、失敗行を warm hit にしない。
  text=text.replace('16384 10 * CELLS', '16384 11 * CELLS')
  text=text.replace('DUP 10 * CELLS AB@CPU-CACHE +', 'DUP 11 * CELLS AB@CPU-CACHE +')
  text=text.replace('DUP AB@CPU-OPERANDS 9 CELLS MOVE',
   'DUP AB@CPU-OPERANDS 9 CELLS MOVE\n 10 CELLS + @ AB@CPU-NEXT !')
  text=text.replace('AB@CPU-TARGET @ OVER 8 CELLS + ! THEN\n DROP AB@STATE-PC @ AB@CPU-LENGTH @ + AB@CPU-NEXT !\n AB@CPU-FLOW @ 0= IF AB@CPU-NEXT @ AB@BUS-PC DROP THEN ;',
   'AB@CPU-TARGET @ OVER 8 CELLS + !\n'
   ' AB@STATE-PC @ AB@CPU-LENGTH @ + DUP AB@CPU-NEXT ! OVER 10 CELLS + !\n'
   ' AB@CPU-FLOW @ 0= IF AB@CPU-NEXT @ 16384 U< 0= IF\n'
   ' 0 OVER ! AB@CPU-NEXT @ -4303 AB@BUS-FAIL THEN THEN DROP THEN ;')
 if pc:
  text=text.replace('DUP AB@STATE-START ! AB@BUS-PC',
   'DUP AB@STATE-START ! DUP 16384 U< 0= IF -4303 AB@BUS-FAIL THEN')
 if fold:
  instruction=body(text, 'AB@CPU-INSTRUCTION')
  awake=body(text, 'AB@CPU-AWAKE').replace('AB@CPU-INSTRUCTION', instruction)
  # DECODE に EXIT がないことを保ち、ループ本体へ展開する。
  decode=body(text, 'AB@CPU-DECODE')
  awake=awake.replace('AB@CPU-DECODE', decode)
  text=text.replace(' AB@CPU-AWAKE REPEAT ;', ' '+awake+' REPEAT ;')
 if irq:
  a=text.index(': AB@CPU-IRQ ( -- )')
  b=text.index(': AB@CPU-SLEEP-STEP', a)
  original=text[a:b]
  prefix=' AB@STATE-DELAY @ IF -1 AB@STATE-DELAY +! EXIT THEN\n AB@STATE-PENDING @ 0= IF EXIT THEN\n'
  ready=original.replace(': AB@CPU-IRQ ( -- )', ': AB@CPU-IRQ-READY ( -- )').replace(prefix, '')
  text=text[:a]+ready+': AB@CPU-IRQ ( -- )\n'+prefix+' AB@CPU-IRQ-READY ;\n'+text[b:]
  guard='AB@STATE-DELAY @ IF -1 AB@STATE-DELAY +! ELSE\n AB@STATE-PENDING @ IF AB@CPU-IRQ-READY THEN THEN'
  a=text.index(': AB@CPU-RUN-AWAKE' if fold else ': AB@CPU-INSTRUCTION')
  tail='AB@CPU-IRQ REPEAT' if fold else 'AB@CPU-IRQ ;'
  text=text[:a]+text[a:].replace(tail, guard+(' REPEAT' if fold else ' ;'),1)

 return text

s=specialize(s)
# Hot traces (fast.fs, 1745) run before each interpreted instruction; 0 when off.
a=': AB@CPU-RUN-AWAKE ( -- )\n BEGIN '
assert s.count(a)==1
s=s.replace(a,'VARIABLE AB@CPU-FAST-XT\n: AB@CPU-RUN-AWAKE ( -- )\n BEGIN AB@CPU-FAST-XT @ ?DUP IF EXECUTE THEN ')

put('cpu.fs',wrappers(s))
