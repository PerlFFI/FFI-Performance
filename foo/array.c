#include <string.h>
#include "foo.h"

/*
 * Array marshalling fixture (cases 37-55 in FFI::Performance::Cases).
 *
 * Each function returns an order-sensitive 32-bit checksum of its input,
 * so a missing, extra, reordered or wrongly converted element changes the
 * result: h = h * 31 + v for each value v, in unsigned 32-bit arithmetic
 * (FFI::Performance::Cases::array_checksum computes the same in Perl).
 * The work per element is a multiply and an add, so marshalling dominates.
 */

#define MIX(h, v) ((h) * 31u + (uint32_t) (v))

static uint32_t
mix_sint64(uint32_t h, int64_t x)
{
  uint64_t u = (uint64_t) x;
  return MIX(h, (uint32_t) u ^ (uint32_t) (u >> 32));
}

/* doubles in the fixture data are multiples of 0.5 */
static uint32_t
mix_double(uint32_t h, double x)
{
  return mix_sint64(h, (int64_t) (x * 2.0));
}

/* each byte, then a terminator that no byte can be; NULL is its own value */
static uint32_t
mix_string(uint32_t h, const char *s)
{
  if(s == NULL)
    return MIX(h, 0xffffffffu);
  for(; *s; s++)
    h = MIX(h, (unsigned char) *s);
  return MIX(h, 0x100u);
}

uint32_t
test_array_sint32(const int32_t *a, size_t n)
{
  uint32_t h = 0;
  size_t i;
  for(i = 0; i < n; i++)
    h = MIX(h, a[i]);
  return h;
}

uint32_t
test_array_uint32(const uint32_t *a, size_t n)
{
  uint32_t h = 0;
  size_t i;
  for(i = 0; i < n; i++)
    h = MIX(h, a[i]);
  return h;
}

uint32_t
test_array_uint8(const uint8_t *a, size_t n)
{
  uint32_t h = 0;
  size_t i;
  for(i = 0; i < n; i++)
    h = MIX(h, a[i]);
  return h;
}

uint32_t
test_array_sint64(const int64_t *a, size_t n)
{
  uint32_t h = 0;
  size_t i;
  for(i = 0; i < n; i++)
    h = mix_sint64(h, a[i]);
  return h;
}

uint32_t
test_array_double(const double *a, size_t n)
{
  uint32_t h = 0;
  size_t i;
  for(i = 0; i < n; i++)
    h = mix_double(h, a[i]);
  return h;
}

uint32_t
test_array_string(const char **a, size_t n)
{
  uint32_t h = 0;
  size_t i;
  for(i = 0; i < n; i++)
    h = mix_string(h, a[i]);
  return h;
}

/*
 * Write-back: returns the checksum of the input and replaces each element
 * with its bitwise complement.  Calling it again restores the input, so
 * repeated calls alternate between two arrays of the same values' sizes
 * and never accumulate or overflow.
 */
uint32_t
test_array_flip_sint32(int32_t *a, size_t n)
{
  uint32_t h = 0;
  size_t i;
  for(i = 0; i < n; i++)
  {
    h = MIX(h, a[i]);
    a[i] = ~a[i];
  }
  return h;
}

/*
 * Scalar, fixed and variable length arrays, a string, an opaque pointer and
 * a size: every argument is mixed into the checksum, and the opaque
 * pointer counts as 1 if it is the one test_opaque_new returns, 2 if not.
 */
uint32_t
test_array_mixed(int32_t a, const double pair[2], const char *s, const int32_t quad[4],
                 const void *p, const uint8_t *bytes, size_t nbytes)
{
  uint32_t h = 0;
  size_t i;
  h = MIX(h, a);
  for(i = 0; i < 2; i++)
    h = mix_double(h, pair[i]);
  h = mix_string(h, s);
  for(i = 0; i < 4; i++)
    h = MIX(h, quad[i]);
  h = MIX(h, p == test_opaque_new() ? 1u : 2u);
  for(i = 0; i < nbytes; i++)
    h = MIX(h, bytes[i]);
  h = MIX(h, (uint32_t) nbytes);
  return h;
}
