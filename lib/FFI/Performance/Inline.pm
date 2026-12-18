package FFI::Performance::Inline;

use strict;
use warnings;
use File::chdir;
use Inline::C 0.56 ();
use Inline
  C => 'DATA',
  inc => "-I$CWD/foo",
  libs => "-L$CWD/foo -lfoostatic",
  ENABLE => 'AUTOWRAP';
use base qw( Exporter );

our @EXPORT = qw(
  test1 test2 test3
  test_zero test_void
  test_sint8 test_uint8 test_sint16 test_uint16
  test_sint32 test_uint32 test_sint64 test_uint64
  test_float test_double test_double_pair test_mixed test_int6
  test_opaque_new test_opaque
  opaque_address
);

# Only signatures Inline can wrap automatically are bound.  Records,
# variadic functions and callbacks would need hand-written glue, which is
# what FFI::Performance::XS already measures.
#
# The declarations below use Perl's typemap types (I8, U16, IV, ...), which
# are the same C types as the <stdint.h> types in foo.h on this platform.

# Helper used by FFI::Performance::Cases: opaque pointers are integers.
sub opaque_address { $_[0] }

1;

__DATA__
__C__

#include <foo.h>

extern int test1(int);
extern const char* test2(const char *);
extern int test3(int,int,int,int,int,int,int,int,int,int);

extern int    test_zero();
extern void   test_void();
extern I8     test_sint8(I8);
extern U8     test_uint8(U8);
extern I16    test_sint16(I16);
extern U16    test_uint16(U16);
extern I32    test_sint32(I32);
extern U32    test_uint32(U32);
extern IV     test_sint64(IV);
extern UV     test_uint64(UV);
extern float  test_float(float);
extern double test_double(double);
extern double test_double_pair(double, double);
extern double test_mixed(I8, U16, I32, IV, float, double);
extern int    test_int6(int, int, int, int, int, int);
extern void * test_opaque_new();
extern void * test_opaque(void *);
