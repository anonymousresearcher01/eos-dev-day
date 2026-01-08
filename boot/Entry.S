    .text
    @ 코드가 위치할 text 섹션

    .code 32
    @ ARM 32비트 명령어 모드

    .global vector_start
    .global vector_end
    @ 외부에서 참조 가능한 심볼로 노출

vector_start:
    LDR		R0, =0x10000000
	LDR		R1, [R0]

vector_end:
    .space 1024, 0
    @ 1024 바이트를 0으로 초기화