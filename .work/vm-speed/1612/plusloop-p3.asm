 11631ba:	test   r11,r11
 11631bd:	je     1162439 <core.fast_loop.runHot+0x15f9>
 11631c3:	mov    rax,r11
 11631c6:	mov    r11,r12
 11631c9:	mov    r12,rdi
 11631cc:	mov    rdx,rax
 11631cf:	lea    rcx,[rax-0x1]
 11631d3:	mov    rsi,QWORD PTR [r14+0x163310]
 11631da:	mov    rdi,rcx
 11631dd:	shl    rdi,0x5
 11631e1:	cmp    BYTE PTR [rsi+rdi*1+0x1b],0x0
 11631e6:	jne    116327e <core.fast_loop.runHot+0x243e>
 11631ec:	lea    rax,[r13+0x10]
 11631f0:	test   rbx,rbx
 11631f3:	je     116329d <core.fast_loop.runHot+0x245d>
 11631f9:	mov    r13,QWORD PTR [r13+0x0]
 11631fd:	add    rsi,rdi
 1163200:	mov    rdi,QWORD PTR [r12+rbx*8-0x8]
 1163205:	add    rbx,0xffffffffffffffff
 1163209:	mov    r15,r8
 116320c:	mov    r8,QWORD PTR [rsi]
 116320f:	mov    r9,r8
 1163212:	sub    r9,QWORD PTR [rsi+0x8]
 1163216:	lea    r10,[r9+rdi*1]
 116321a:	xor    r10,r9
 116321d:	xor    r9,rdi
 1163220:	add    r8,rdi
 1163223:	mov    QWORD PTR [rsi],r8
 1163226:	mov    r8,r15
 1163229:	test   r10,r9
 116322c:	lea    r9,[rip+0x11b00d]        # 127e240 <__jmptab_29074>
 1163233:	lea    r10,[r14+0xff0]
 116323a:	js     116326a <core.fast_loop.runHot+0x242a>
 116323c:	mov    rax,r13
 116323f:	shl    rax,0x4
 1163243:	add    rax,r10
 1163246:	mov    rcx,rax
 1163249:	sub    rcx,QWORD PTR [rbp-0x58]
 116324d:	cmp    rcx,QWORD PTR [rbp-0x50]
 1163251:	jae    11632c5 <core.fast_loop.runHot+0x2485>
 1163253:	mov    rcx,rdx
 1163256:	movzx  edx,BYTE PTR [rax+0x8]
 116325a:	mov    r13,rax
 116325d:	mov    rdi,r12
 1163260:	mov    r12,r11
 1163263:	mov    r11,rcx
 1163266:	jmp    QWORD PTR [r9+rdx*8]
 116326a:	movzx  edx,BYTE PTR [rax+0x8]
 116326e:	mov    r13,rax
 1163271:	mov    rdi,r12
 1163274:	mov    r12,r11
 1163277:	mov    r11,rcx
 116327a:	jmp    QWORD PTR [r9+rdx*8]
 116327e:	mov    eax,r13d
 1163281:	sub    eax,r10d
 1163284:	shr    eax,0x4
 1163287:	mov    QWORD PTR [r14+0x101af8],rbx
 116328e:	mov    QWORD PTR [r14+0x163320],rdx
 1163295:	mov    rcx,QWORD PTR [r11]
 1163298:	jmp    11615c0 <core.fast_loop.runHot+0x780>
 116329d:	sub    eax,r10d
 11632a0:	shr    eax,0x4
 11632a3:	mov    WORD PTR [r14+0x564a12],ax
 11632ab:	mov    QWORD PTR [r14+0x101af8],0x0
 11632b6:	mov    QWORD PTR [r14+0x163320],rdx
 11632bd:	mov    rcx,QWORD PTR [r11]
 11632c0:	jmp    116311f <core.fast_loop.runHot+0x22df>
 11632c5:	mov    QWORD PTR [r14+0x101af8],rbx
 11632cc:	mov    QWORD PTR [r14+0x163320],rdx
 11632d3:	mov    rax,QWORD PTR [r11]
 11632d6:	mov    WORD PTR [rax+0x8],r13w
 11632db:	mov    eax,0x10000
 11632e0:	jmp    11620fb <core.fast_loop.runHot+0x12bb>