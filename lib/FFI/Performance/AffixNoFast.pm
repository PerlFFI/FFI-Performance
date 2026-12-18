package FFI::Performance::AffixNoFast;

use strict;
use warnings;
use FFI::Performance::AffixCommon;
use base qw( Exporter );

# Same Affix release, patched (affix/Affix-v1.4.4-no-fast-xsub.patch) so that
# every binding goes through the general-purpose infix dispatch path.

our @EXPORT = qw( test1 test2 test3 test4 test5 );

# test4 writes back through its pointers: the benchmark treats losing this
# as a failure (see case 06 in bin/ffi-performance-benchmark).
our $WRITEBACK = 1;

BEGIN {
  FFI::Performance::AffixCommon->load('nofast');
  FFI::Performance::AffixCommon->bind(__PACKAGE__);

  my @fast = grep { $FFI::Performance::AffixCommon::DISPATCH{$_} eq 'fast' }
             sort keys %FFI::Performance::AffixCommon::DISPATCH;
  die "patched Affix still selected a specialized XSUB for: @fast" if @fast;
}

1;
