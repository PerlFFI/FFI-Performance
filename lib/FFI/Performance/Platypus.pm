package FFI::Performance::Platypus;

use strict;
use warnings;
use FFI::Platypus::Declare
  'int', 'string',
  [ 'int*' => 'int_p'],
  [ 'int[]' => 'int_a'];
use FFI::CheckLib qw( find_lib );
use FFI::Performance::PlatypusCommon;
use base qw( Exporter );

our @EXPORT = (
  qw( test1 test2 test3 test4 test5 ),
  @FFI::Performance::PlatypusCommon::FUNCTIONS,
  @FFI::Performance::PlatypusCommon::HELPERS,
);

# test4 writes back through its pointers: the benchmark treats losing this
# as a failure (see case 06 in FFI::Performance::Cases).
our $WRITEBACK = 1;

my $lib = find_lib lib => 'foo', libpath => 'foo';

die "no such library $lib" unless -e $lib;
  
lib $lib;

attach test1 => [int] => int;
attach test2 => [string] => string;
attach test3 => [int,int,int,int,int,int,int,int,int,int] => int; 
attach test4 => [int_p, int_p] => int;
attach test5 => [int, int_a] => int;

# The other signatures use an api => 2 instance (records, closures and
# variadic functions); attach still installs plain xsubs into this package.
{
  my $ffi = FFI::Performance::PlatypusCommon->ffi;
  $ffi->attach( $_ => FFI::Performance::PlatypusCommon->signature($_) )
    for @FFI::Performance::PlatypusCommon::FUNCTIONS;
  FFI::Performance::PlatypusCommon->install_helpers(__PACKAGE__);
}

1;
