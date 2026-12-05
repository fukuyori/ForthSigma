 11632f9:	test   r9,r9
 11632fc:	je     1162474 <core.fast_loop.runHot+0x1634>
 1163302:	mov    r11,r12
 1163305:	mov    r12,rdi
 1163308:	lea    rcx,[r9-0x1]
 116330c:	mov    rsi,QWORD PTR [r14+0x163310]
 1163313:	mov    rdi,rcx
 1163316:	shl    rdi,0x5
 116331a:	cmp    BYTE PTR [rsi+rdi*1+0x1b],0x0
 116331f:	jne    11633ba <core.fast_loop.runHot+0x257a>
 1163325:	lea    rax,[r13+0x10]
 1163329:	test   rbx,rbx
 116332c:	je     11633df <core.fast_loop.runHot+0x259f>
 1163332:	mov    rdx,r9
 1163335:	mov    r13,QWORD PTR [r13+0x0]
 1163339:	add    rsi,rdi
 116333c:	mov    rdi,QWORD PTR [r12+rbx*8-0x8]
 1163341:	add    rbx,0xffffffffffffffff
 1163345:	mov    r8,QWORD PTR [rsi]
 1163348:	mov    r9,r8
 116334b:	sub    r9,QWORD PTR [rsi+0x8]
 116334f:	mov    r15,r10
 1163352:	lea    r10,[r9+rdi*1]
 1163356:	xor    r10,r9
 1163359:	xor    r9,rdi
 116335c:	add    r8,rdi
 116335f:	mov    QWORD PTR [rsi],r8
 1163362:	lea    r8,[rip+0x11b057]        # 127e3c0 <__jmptab_29063>
 1163369:	test   r10,r9
 116336c:	mov    r10,r15
 116336f:	js     11633a6 <core.fast_loop.runHot+0x2566>
 1163371:	mov    rax,r13
 1163374:	shl    rax,0x4
 1163378:	lea    rcx,[r14+0xff0]
 116337f:	add    rax,rcx
 1163382:	mov    rcx,rax
 1163385:	sub    rcx,QWORD PTR [rbp-0x50]
 1163389:	cmp    rcx,QWORD PTR [rbp-0x40]
 116338d:	jae    116340d <core.fast_loop.runHot+0x25cd>
 116338f:	mov    rcx,rdx
 1163392:	movzx  edx,BYTE PTR [rax+0x8]
 1163396:	mov    r9,rcx
 1163399:	mov    r13,rax
 116339c:	mov    rdi,r12
 116339f:	mov    r12,r11
 11633a2:	jmp    QWORD PTR [r8+rdx*8]
 11633a6:	movzx  edx,BYTE PTR [rax+0x8]
 11633aa:	mov    r9,rcx
 11633ad:	mov    r13,rax
 11633b0:	mov    rdi,r12
 11633b3:	mov    r12,r11
 11633b6:	jmp    QWORD PTR [r8+rdx*8]
 11633ba:	mov    eax,r13d
 11633bd:	lea    rcx,[r14+0xff0]
 11633c4:	sub    eax,ecx
 11633c6:	shr    eax,0x4
 11633c9:	mov    QWORD PTR [r14+0x101af8],rbx
 11633d0:	mov    QWORD PTR [r14+0x163320],r9
 11633d7:	mov    rcx,QWORD PTR [r11]
 11633da:	jmp    11615c3 <core.fast_loop.runHot+0x783>
 11633df:	lea    rcx,[r14+0xff0]
 11633e6:	sub    eax,ecx
 11633e8:	shr    eax,0x4
 11633eb:	mov    WORD PTR [r14+0x564a12],ax
 11633f3:	mov    QWORD PTR [r14+0x101af8],0x0
 11633fe:	mov    QWORD PTR [r14+0x163320],r9
 1163405:	mov    rcx,QWORD PTR [r11]
 1163408:	jmp    1163260 <core.fast_loop.runHot+0x2420>
 116340d:	mov    QWORD PTR [r14+0x101af8],rbx
 1163414:	mov    QWORD PTR [r14+0x163320],rdx
 116341b:	mov    rax,QWORD PTR [r11]
 116341e:	mov    WORD PTR [rax+0x8],r13w
 1163423:	mov    eax,0x10000
 1163428:	jmp    116211a <core.fast_loop.runHot+0x12da>