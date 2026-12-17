use strict;
use warnings;
use Test::More;

plan skip_all => 'Affix not built (run ./Build affix)' unless -d '_affix/nofast';
plan tests => 6;

require FFI::Performance::AffixNoFast;
FFI::Performance::AffixNoFast->import;

is test1(22), 22, 'test1(22) = 22';
is test2("hi there"), "hi there", "test2('hi there') = 'hi there'";
is test3(1,2,3,4,5,6,7,8,9,10), 1+2+3+4+5+6+7+8+9+10, "test3(1,2,3,4,5,6,7,8,9,10) = " . (1+2+3+4+5+6+7+8+9+10);
is test4(\3, \4), 9, 'test4(\3,\4) = 9';
is test5(9, [1,2,3,4,5,6,7,8,9]), 45, "test5(9, [1,2,3,4,5,6,7,8,9]) = 45";

my %dispatch = FFI::Performance::AffixCommon->dispatch;
is_deeply [ grep { $dispatch{$_} ne q{generic} } sort keys %dispatch ], [], q{every binding uses generic dispatch};
