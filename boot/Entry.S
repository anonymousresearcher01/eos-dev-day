#include "ARMv7AR.h"
#include "MemoryMap.h"

.text
    @ 코드가 위치할 text 섹션

    .code 32
    @ ARM 32비트 명령어 모드

    .global vector_start
    .global vector_end
    @ 외부에서 참조 가능한 심볼로 노출

vector_start:
    LDR PC, reset_handler_addr
    LDR PC, undef_handler_addr
    LDR PC, svc_handler_addr
    LDR PC, pftch_abt_handler_addr
    LDR PC, data_abt_handler_addr
    B   .
    @ 무한루프
    LDR PC, irq_handler_addr
    LDR PC, fiq_handler_addr

    reset_handler_addr:     .word reset_handler
    undef_handler_addr:     .word dummy_handler
    svc_handler_addr:       .word dummy_handler
    pftch_abt_handler_addr: .word dummy_handler
    data_abt_handler_addr:  .word dummy_handler
    irq_handler_addr:       .word dummy_handler
    fiq_handler_addr:       .word dummy_handler
vector_end:
reset_handler:
        MRS r0, cpsr
        BIC r1, r0, #0x1F
        ORR r1, r1, #ARM_MODE_BIT_SVC
        MSR cpsr, r1
        LDR sp, =SVC_STACK_TOP

        MRS r0, cpsr
        BIC r1, r0, #0x1F
        ORR r1, r1, #ARM_MODE_BIT_IRQ
        MSR cpsr, r1
        LDR sp, =IRQ_STACK_TOP

        MRS r0, cpsr
        BIC r1, r0, #0x1F
        ORR r1, r1, #ARM_MODE_BIT_FIQ
        MSR cpsr, r1
        LDR sp, =FIQ_STACK_TOP

        MRS r0, cpsr
        BIC r1, r0, #0x1F
        ORR r1, r1, #ARM_MODE_BIT_ABT
        MSR cpsr, r1
        LDR sp, =ABT_STACK_TOP

        MRS r0, cpsr
        BIC r1, r0, #0x1F
        ORR r1, r1, #ARM_MODE_BIT_UND
        MSR cpsr, r1
        LDR sp, =UND_STACK_TOP

        MRS r0, cpsr
        BIC r1, r0, #0x1F
        ORR r1, r1, #ARM_MODE_BIT_SYS
        MSR cpsr, r1
        LDR sp, =USRSYS_STACK_TOP

        BL main

dummy_handler:
    B .
.end