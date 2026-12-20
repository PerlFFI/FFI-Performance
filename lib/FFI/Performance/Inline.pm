package FFI::Performance::Inline;

use strict;
use warnings;
use Config;
use Digest::SHA ();
use File::chdir;
use Inline::C 0.56 ();

# Only signatures Inline can wrap automatically are bound.  Records,
# variadic functions and callbacks would need hand-written glue, which is
# what FFI::Performance::XS already measures.
#
# The declarations use Perl's typemap types (I8, U16, IV, ...), which are
# the same C types as the <stdint.h> types in foo.h when IVs are 64 bits.
# With 32-bit IVs, IV and UV cannot hold int64_t and uint64_t, so the
# functions that need them (test_sint64, test_uint64 and test_mixed) are
# left out, and the benchmark reports those cases as unsupported.

our $C_CODE;

BEGIN {
  # Inline reuses its build in _Inline when the C code is unchanged, but
  # that build also depends on the headers and the static library in foo/.
  # A digest of them in the C code makes Inline rebuild when they change.
  my $sha = Digest::SHA->new(256);
  $sha->addfile($_, 'b') for sort(glob "$CWD/foo/*.h"), "$CWD/foo/libfoostatic.a";
  $C_CODE = "/* fixture: @{[ $sha->hexdigest ]} */\n";

  $C_CODE .= <<'C';
#include <foo.h>

extern int test1(int);
extern const char* test2(const char *);
extern int test3(int,int,int,int,int,int,int,int,int,int);

extern int    test_zero();
extern void   test_void();
extern int    test_void_count();
extern I8     test_sint8(I8);
extern U8     test_uint8(U8);
extern I16    test_sint16(I16);
extern U16    test_uint16(U16);
extern I32    test_sint32(I32);
extern U32    test_uint32(U32);
extern float  test_float(float);
extern double test_double(double);
extern double test_double_pair(double, double);
extern int    test_int6(int, int, int, int, int, int);
extern void * test_opaque_new();
extern void * test_opaque(void *);
C

  $C_CODE .= <<'C' if $Config{ivsize} >= 8;
extern IV     test_sint64(IV);
extern UV     test_uint64(UV);
extern double test_mixed(I8, U16, I32, IV, float, double);
C
}

use Inline
  C => $C_CODE,
  inc => "-I$CWD/foo",
  libs => "-L$CWD/foo -lfoostatic",
  ENABLE => 'AUTOWRAP';
use base qw( Exporter );

our @EXPORT = grep { __PACKAGE__->can($_) } qw(
  test1 test2 test3
  test_zero test_void test_void_count
  test_sint8 test_uint8 test_sint16 test_uint16
  test_sint32 test_uint32 test_sint64 test_uint64
  test_float test_double test_double_pair test_mixed test_int6
  test_opaque_new test_opaque
  opaque_address
);

# Helper used by FFI::Performance::Cases: opaque pointers are integers.
sub opaque_address { $_[0] }

1;
