use strict;
use warnings;
use Test::More;

plan skip_all => 'Affix not built (run ./Build affix)' unless -d '_affix/plain';
plan tests => 12;

require FFI::Performance::Affix;
FFI::Performance::Affix->import;

is test1(22), 22, 'test1(22) = 22';
is test2("hi there"), "hi there", "test2('hi there') = 'hi there'";
is test3(1,2,3,4,5,6,7,8,9,10), 1+2+3+4+5+6+7+8+9+10, "test3(1,2,3,4,5,6,7,8,9,10) = " . (1+2+3+4+5+6+7+8+9+10);
is test4(\3, \4), 9, 'test4(\3,\4) = 9';
{
  # distinct writable values: catches a write-back to the wrong scalar
  my($x, $y) = (3, 4);
  is test4(\$x, \$y), 9, 'test4(\$x = 3, \$y = 4) = 9';
  is $x, 4, 'test4 writes 4 back to $x';
  is $y, 5, 'test4 writes 5 back to $y';
}
is test5(9, [1,2,3,4,5,6,7,8,9]), 45, "test5(9, [1,2,3,4,5,6,7,8,9]) = 45";

# Affix v1.4.4 ignores the declared VarArgs[SInt64] and passes plain integers
# to a variadic function as sint32.  make_varargs coerces them to SInt64.
# If a later Affix release passes them as declared, the second test fails
# and the coercion in FFI::Performance::AffixCommon can be reconsidered.
is test_varargs(3, @{ make_varargs(5000000000, -3000000000, 4000000000) }), '6000000000',
  'variadic int64_t values are passed exactly with make_varargs';
is test_varargs(3, 5000000000, -3000000000, 4000000000), '1705032704',
  'without coercion Affix passes them as 32-bit integers';

my %dispatch = FFI::Performance::AffixCommon->dispatch;
# Affix v1.4.4 has specialized XSUBs for these of the benchmark signatures
# (one to three plain double, float, int32 or uint32 arguments); everything
# else uses generic dispatch.
is_deeply
  [ sort grep { $dispatch{$_} eq 'fast' } keys %dispatch ],
  [ sort qw( test1 test_sint32 test_uint32 test_float test_double test_double_pair ) ],
  'specialized XSUBs are used for exactly the qualifying signatures';
is_deeply
  [ sort grep { $dispatch{$_} !~ /^(fast|generic)$/ } keys %dispatch ],
  [],
  'every binding has a known dispatch path';
