# 데이터시트 읽기 (=하드웨어 정보 읽기)
임베디드 하드웨어 상에서 작성한 펌웨어를 구동할 때에는 하드웨어와 어떻게 상호작용할 지에 대해서 매우 잘 알고 있어야 한다.
특히, 이 상호작용이란 **본질적으로 소프트웨어가 하드웨어에 정보를 입력하거나 정보를 가져오는 작업** 등과 같이 아주 기본적으로 요구되는 작업들을 말한다.
일반적으로 소프트웨어는 `하드웨어의 레지스터 (Register)` 라는 것을 인터페이스로써 활용해서 상호 작용을 한다.
그래서 펌웨어 개발 프로젝트에서는 대상 하드웨어에서 제공하는 레지스터의 목록과 그 의미를 명확히 알아야 하드웨어의 잠재력을 최대한 발휘할 수 있다.

하드웨어의 레지스터 목록과 의미를 명확히 알기 위해서는 `Data Sheet (데이터시트)` 를 볼 수 밖에 없다. 데이터 시트 (Data Sheet) 란 해당 하드웨어가 가지고 있는 레지스터의 목록과 설명 그리고 레지스터에 어떤 값을 썼을 때 하드웨어가 어떻게 동작하는 지 등에 관한 기술 문서이다 (물론 다른 정보도 있음).

## 데이터 시트를 참조해서 하드웨어로부터 정보를 읽어보는 실습
본 실습에서는 데이터 시트를 참조해서 하드웨어로부터 정보를 읽어서 레지스터 의미를 검토해보는 실습을 진행한다.

### 1단계: 데이터 시트 확인
우선 [ARM 개발자 문서](https://developer.arm.com/) 에 방문해서, 아래 그림처럼 `status system control register` 문서에서 `SYS_ID` 를 찾아 들어간다.

<img src="../assets/arm_dev_rvpb.png" width="500">
<img src="../assets/ID_Register.png" width="500">

이 문서에 따르면, RealViewPB 보드에서 ID Register 를 `SYS_ID` 라고 부르는 것을 알 수 있고, 이 SYS_ID 의 base address 는 0x10000000 이라고 지정되어 있는 것도 확인할 수 있다. 

이 문서를 토대로 SYS_ID 라는 이름의 레지스터 내부에 어떤 값들이 어떻게 존재하는지 알 수 있는데 특별히, `HBI` 부분과 `ARCH` 부분이 각각의 Reset 값 (`0x178` 과 `0x5`) 을 지니고 있는 것을 확인할 수 있다. 
이 부분은 기본 값으로 미리 사전에 지정되어 있는 값으로 Read-Only 이기 때문에 해당 레지스터 부분에 대한 쓰기가 예컨데 하드웨어적으로 금지되어 있을 것이다.
그래서 다음 단계에서 이 SYS_ID 레지스터를 읽어보고 Read-only 파트를 검증해본다.

### 2단계: boot/Entry.S 수정
우선, `boot/Entry.S` 파일을 아래와 같이 수정한다.
```armasm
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
```

`LDR R0, =0x10000000` 명령어는 R0 에 0x10000000 숫자를 로드하라는 의미이다. 
`LDR R1, [R0]` 명령어는 R0 에 저장된 실제 값을 읽어서 R1 에 로드하라는 의미이다.
우리의 ARM 기반 RealViewPB 보드에서 0x10000000 메모리 주소 (메모리 맵핑된 하드웨어 레지스터 주소) 가 SYS_ID 레지스터 주소이므로 이 값을 읽어서 내용물을 보기 위해서 이러한 코드를 제작했다.

## 3단계: QEMU 로 보드 동작 후 검증
이 단계에서는 실제 의도한 값이 레지스터로부터 잘 읽혀지는지 아래 명령어로 검증한다.

```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ make debug
```

다른 프로세스로 아래 명령어 입력한다.

```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ make gdb
gdb-multiarch
GNU gdb (Ubuntu 10.2-0ubuntu1~20.04~1) 10.2
Copyright (C) 2021 Free Software Foundation, Inc.
License GPLv3+: GNU GPL version 3 or later <http://gnu.org/licenses/gpl.html>
This is free software: you are free to change and redistribute it.
There is NO WARRANTY, to the extent permitted by law.
Type "show copying" and "show warranty" for details.
This GDB was configured as "x86_64-linux-gnu".
Type "show configuration" for configuration details.
For bug reporting instructions, please see:
<https://www.gnu.org/software/gdb/bugs/>.
Find the GDB manual and other documentation resources online at:
    <http://www.gnu.org/software/gdb/documentation/>.

For help, type "help".
Type "apropos word" to search for commands related to "word".
(gdb) target remote:1234
(gdb) file build/navilos.axf 
A program is being debugged already.
Are you sure you want to change the file? (y or n) y
Reading symbols from build/navilos.axf...
(gdb) list
1           .text
2           @ 코드가 위치할 text 섹션
3
4           .code 32
5           @ ARM 32비트 명령어 모드
6
7           .global vector_start
8           .global vector_end
9           @ 외부에서 참조 가능한 심볼로 노출
10
(gdb)
```

위 상황에서 `file build/navilos.axf` 은 gdb 로 실행 파일 자체를 읽기 위해서 로드하는 과정이고, 실행 파일이 제대로 올려져있는지 `list`로 체크하고 있다.

다음으로, 아래와 같이 `i r (info register)` 명령어로 현재 레지스터 상태를 체크하고 `s (step)` 명령어로 한 줄씩 명령 수행시킨다.
```bash
(gdb) i r
r0             0x0                 0
r1             0x0                 0
r2             0x0                 0
r3             0x0                 0
r4             0x0                 0
r5             0x0                 0
r6             0x0                 0
r7             0x0                 0
r8             0x0                 0
r9             0x0                 0
r10            0x0                 0
r11            0x0                 0
r12            0x0                 0
sp             0x0                 0x0 <vector_start>
lr             0x0                 0
pc             0x0                 0x0 <vector_start>
cpsr           0x400001d3          1073742291
...
(gdb) s
vector_start () at boot/Entry.S:13
13              LDR             R1, [R0]
(gdb) i r
r0             0x10000000          268435456
r1             0x0                 0
r2             0x0                 0
r3             0x0                 0
r4             0x0                 0
r5             0x0                 0
r6             0x0                 0
r7             0x0                 0
r8             0x0                 0
r9             0x0                 0
r10            0x0                 0
r11            0x0                 0
r12            0x0                 0
sp             0x0                 0x0 <vector_start>
lr             0x0                 0
pc             0x4                 0x4 <vector_start+4>
cpsr           0x400001d3          1073742291
...
(gdb) s
0x00000408 in ?? ()
(gdb) i r
r0             0x10000000          268435456
r1             0x1780500           24642816
r2             0x0                 0
r3             0x0                 0
r4             0x0                 0
r5             0x0                 0
r6             0x0                 0
r7             0x0                 0
r8             0x0                 0
r9             0x0                 0
r10            0x0                 0
r11            0x0                 0
r12            0x0                 0
sp             0x0                 0x0 <vector_start>
lr             0x0                 0
pc             0x408               0x408
cpsr           0x400001d3          1073742291
```
`LDR R1, [R0]` 명령어까지 수행한 이후, R1 레지스터에 `0x1780500` 값을 확인할 수 있다. 이 값을 2진수로 바꿔보면, `00000001 01111000 00000101 00000000` 와 같다.
이 값을 SYS_ID 레지스터의 Bit 필드들의 크기에 따라 분해해보면, 아래 표의 정보로 해석할 수 있다.

| **레지스터** | **REV [31:28]** | **HBI [27:16]** | **BUILD [15:12]** | **ARCH [11:8]** | **FPGA [7:0]** |
| --- | --- | --- | --- | --- | --- |
| Binary | 0000 | 000101111000 | 0000 | 0101 | 00000000 |
| Hex | 0x0 | `0x178` | 0x0 | `0x5` | 0x00 |

이로써, SYS_ID 의 `HBI` 부분과 `ARCH` 부분이 잘 읽혀지는 것을 통해, 데이터시트를 보는 법과 실제로 레지스터를 읽어서 확인하는 실습을 종료한다.