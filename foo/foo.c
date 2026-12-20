#include <stdarg.h>
#include <string.h>
#include "foo.h"

int
test1(int input)
{
  return input;
}

const char *
test2(const char *input)
{
  return input;
}

int
test3(int in1, int in2, int in3, int in4, int in5, int in6, int in7, int in8, int in9, int in10)
{
  return in1 + in2 + in3 + in4 + in5 + in6 + in7 + in8 + in9 + in10;
}

int
test4(int *ptr1, int *ptr2)
{
  (*ptr1)++;
  (*ptr2)++;
  return (*ptr1) + (*ptr2);
}

int
test5(int size, int *a)
{
  int i,ret;
  for(i=0,ret=0; i<size; i++)
    ret += a[i];
  return ret;
}

/*
 * Functions for the wider set of signatures in FFI::Performance::Cases.
 * They are kept trivial so that call overhead dominates, but each result
 * depends on its inputs so that wrong marshalling is detected.
 */

static volatile int test_void_calls = 0;
static int test_opaque_target = 0;

int      test_zero(void)                { return 42; }
void     test_void(void)                { test_void_calls++; }
/* not timed: lets the correctness check confirm that test_void was called */
int      test_void_count(void)          { return test_void_calls; }
int8_t   test_sint8(int8_t x)           { return x; }
uint8_t  test_uint8(uint8_t x)          { return x; }
int16_t  test_sint16(int16_t x)         { return x; }
uint16_t test_uint16(uint16_t x)        { return x; }
int32_t  test_sint32(int32_t x)         { return x; }
uint32_t test_uint32(uint32_t x)        { return x; }
int64_t  test_sint64(int64_t x)         { return x; }
uint64_t test_uint64(uint64_t x)        { return x; }
float    test_float(float x)            { return x; }
double   test_double(double x)          { return x; }
double   test_double_pair(double a, double b) { return a + b; }

double
test_mixed(int8_t a, uint16_t b, int32_t c, int64_t d, float e, double f)
{
  return (double)a + (double)b + (double)c + (double)d + (double)e + f;
}

int
test_int6(int a, int b, int c, int d, int e, int f)
{
  return a + b + c + d + e + f;
}

void *test_opaque_new(void)   { return &test_opaque_target; }
void *test_opaque(void *p)    { return p; }

/* order-sensitive, so swapped or misplaced members are detected */
int32_t test_point_ptr(const test_point_t *p) { return p->x * 100 + p->y; }
int32_t test_point_val(test_point_t p)        { return p.x * 100 + p.y; }

test_point_t
test_point_ret(int32_t x, int32_t y)
{
  test_point_t p;
  p.x = x;
  p.y = y;
  return p;
}

int64_t
test_varargs(int count, ...)
{
  va_list ap;
  int64_t total = 0;
  int i;
  va_start(ap, count);
  for(i = 0; i < count; i++)
    total += va_arg(ap, int64_t);
  va_end(ap);
  return total;
}

int
test_callback(test_callback_t cb, int x)
{
  return cb(x) + 1;
}

/*
 * Handles for the object(Class) cases.  Two long-lived handles point at each
 * other, so a function can return a handle other than its argument without
 * allocating: nothing here allocates or frees, and the handles are never
 * freed, so a Perl object wrapping one can be created and destroyed freely.
 * NULL is tolerated so that a failed conversion is reported by the
 * correctness check instead of crashing.
 */

struct test_handle {
  int32_t value;
  struct test_handle *peer;
};

static test_handle_t test_handle_a;
static test_handle_t test_handle_b = { 22, &test_handle_a };
static test_handle_t test_handle_a = { 11, &test_handle_b };

test_handle_t *test_handle_first(void)              { return &test_handle_a; }
int32_t        test_handle_value(const test_handle_t *h) { return h ? h->value : -1; }
test_handle_t *test_handle_peer(const test_handle_t *h)  { return h ? h->peer : NULL; }

/* every input is observable: the string's length, n and the handle's value */
int32_t
test_handle_mixed(const test_handle_t *h, const char *name, int32_t n, int32_t *out)
{
  if(h == NULL || name == NULL || out == NULL)
    return -1;
  *out = h->value * 100 + n;
  return (int32_t) strlen(name);
}
