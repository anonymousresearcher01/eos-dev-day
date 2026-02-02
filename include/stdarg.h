#ifndef INCLUDE_STDARG_H
#define INCLUDE_STDARG_H
typedef __builtin_va_list va_list;  // va_list 라는 타입을 정의하는 부분
// 가변인자에 대한 모든 세부 구현은 컴파일러 빌트인을 통해서 관리할 예정.

#define va_start(v, l) __builtin_va_start(v, l)
// 가변 인자를 읽기 시작할 때 호출. 여기서, l 은 마지막 고정 인자 이름
#define va_end(v) __builtin_va_end(v)
// 가변 인자 사용이 끝났음을 알리는 매크로
#define va_arg(v, l) __builtin_va_arg(v, l)
// 가변 인자를 하나 읽어오는 매크로. 여기서, l 은 읽고 싶은 타입

#endif /* INCLUDE_STDARG_H_ */