package FFI::Performance::XS;

use strict;
use warnings;
use base qw( Exporter );

our @EXPORT = qw( test1 test2 test3 test4 test5 );

# test4 writes back through its pointers: the benchmark treats losing this
# as a failure (see case 06 in bin/ffi-performance-benchmark).
our $WRITEBACK = 1;

our $VERSION = '0.01';

require XSLoader;
XSLoader::load('FFI::Performance::XS', $VERSION);

sub new
{
  my($class) = @_;
  bless {}, $class;
}

1;
