package FFI::Performance::PlatypusAttach;

use strict;
use warnings;
use FFI::Performance::PlatypusCommon;
use base qw( Exporter );

# FFI::Platypus with every function attached as an xsub.  Compare
# FFI::Performance::PlatypusCall, which calls the same signatures through
# function objects.

our @EXPORT = (
  @FFI::Performance::PlatypusCommon::FUNCTIONS,
  @FFI::Performance::PlatypusCommon::HELPERS,
);

# test4 writes back through its pointers: the benchmark treats losing this
# as a failure (see case 06 in FFI::Performance::Cases).
our $WRITEBACK = 1;

{
  my $ffi = FFI::Performance::PlatypusCommon->ffi;
  $ffi->attach( $_ => FFI::Performance::PlatypusCommon->signature($_) )
    for @FFI::Performance::PlatypusCommon::FUNCTIONS;
  FFI::Performance::PlatypusCommon->install_helpers(__PACKAGE__);
}

1;
