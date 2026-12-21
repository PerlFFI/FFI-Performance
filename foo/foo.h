#ifndef FOO_H
#define FOO_H

#include <stdint.h>

int test1(int input);
const char * test2(const char *input);
int test3(int in1, int in2, int in3, int in4, int in5, int in6, int in7, int in8, int in9, int in10);
int test4(int *ptr1, int *ptr2);
int test5(int size, int *a);

/* see foo.c and FFI::Performance::Cases */
int      test_zero(void);
void     test_void(void);
int      test_void_count(void);
int8_t   test_sint8(int8_t);
uint8_t  test_uint8(uint8_t);
int16_t  test_sint16(int16_t);
uint16_t test_uint16(uint16_t);
int32_t  test_sint32(int32_t);
uint32_t test_uint32(uint32_t);
int64_t  test_sint64(int64_t);
uint64_t test_uint64(uint64_t);
float    test_float(float);
double   test_double(double);
double   test_double_pair(double, double);
double   test_mixed(int8_t, uint16_t, int32_t, int64_t, float, double);
int      test_int6(int, int, int, int, int, int);
void *   test_opaque_new(void);
void *   test_opaque(void *);

typedef struct {
  int32_t x;
  int32_t y;
} test_point_t;

int32_t      test_point_ptr(const test_point_t *);
int32_t      test_point_val(test_point_t);
test_point_t test_point_ret(int32_t, int32_t);

int64_t test_varargs(int count, ...);

typedef int (*test_callback_t)(int);
int test_callback(test_callback_t, int);

/* an opaque native handle, wrapped by object(Class) in Perl */
typedef struct test_handle test_handle_t;
test_handle_t *test_handle_first(void);
int32_t        test_handle_value(const test_handle_t *);
test_handle_t *test_handle_peer(const test_handle_t *);
int32_t        test_handle_mixed(const test_handle_t *, const char *, int32_t, int32_t *);

/* arrays: see foo/array.c */
#include <stddef.h>
uint32_t test_array_sint32(const int32_t *, size_t);
uint32_t test_array_uint32(const uint32_t *, size_t);
uint32_t test_array_uint8(const uint8_t *, size_t);
uint32_t test_array_sint64(const int64_t *, size_t);
uint32_t test_array_double(const double *, size_t);
uint32_t test_array_string(const char **, size_t);
uint32_t test_array_flip_sint32(int32_t *, size_t);
uint32_t test_array_mixed(int32_t, const double[2], const char *, const int32_t[4],
                          const void *, const uint8_t *, size_t);

#endif
