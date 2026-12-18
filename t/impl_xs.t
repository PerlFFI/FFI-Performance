use strict;
use warnings;
use Test::More;
BEGIN {
  plan skip_all => 'test requires XS build' unless eval q{ require FFI::Performance::XS; };
}
use FFI::Performance::XS;

plan tests => 8;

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

