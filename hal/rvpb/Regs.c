#include <stdint.h>

#include "Uart.h"

volatile PL011_t* Uart = (PL011_t*)UART_BASE_ADDRESS0;
// volatile 은 컴파일러 최적화 과정에서 Uart 변수에 대한 최적화는 피하고,
// 메모리 연산으로 실행하도록 강제함.
// 이는 레지스터에 있는 값을 접근하는게 아니라 전부 메모리를 참조하는 연산이므로
// 레지스터를 가지고 접근하는 연산을 수행할 때 최적화되어 일부의 연산이 사라지는
// 것을 방지하도록 하기 위함.