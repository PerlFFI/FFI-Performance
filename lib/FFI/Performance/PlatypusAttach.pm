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
  @FFI::Performance::PlatypusCommon::HANDLE_FUNCTIONS,
);

# test4 writes back through its pointers: the benchmark treats losing this
# as a failure (see case 06 in FFI::Performance::Cases).
our $WRITEBACK = 1;

# array arguments are written back: losing this is a failure (cases 52-54)
our $ARRAY_WRITEBACK = 1;

{
  my $ffi = FFI::Performance::PlatypusCommon->ffi;
  $ffi->attach( [ FFI::Performance::PlatypusCommon->native($_) => $_ ] => FFI::Performance::PlatypusCommon->signature($_) )
    for @FFI::Performance::PlatypusCommon::FUNCTIONS;

  # The handle functions are attached into the handle class, as methods, and
  # the same xsubs are exported as test_handle_<method> (see cases 28-36).
  foreach my $f (FFI::Performance::PlatypusCommon->handle_functions(__PACKAGE__ . '::Handle'))
  {
    my($method, $native, $args, $ret) = @$f;
    $ffi->attach( [ $native => __PACKAGE__ . "::Handle::$method" ] => $args => $ret );
    no strict 'refs';
    *{"test_handle_$method"} = \&{__PACKAGE__ . "::Handle::$method"};
  }

  FFI::Performance::PlatypusCommon->install_helpers(__PACKAGE__);
}

1;
