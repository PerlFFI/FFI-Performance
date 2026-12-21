package FFI::Performance::PlatypusCall;

use strict;
use warnings;
use FFI::Performance::PlatypusCommon;
use base qw( Exporter );

# FFI::Platypus with every function called through a function object from a
# Perl sub, instead of attached as an xsub (compare
# FFI::Performance::PlatypusAttach, which uses the same signatures).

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
  foreach my $name (@FFI::Performance::PlatypusCommon::FUNCTIONS)
  {
    my $function = $ffi->function( FFI::Performance::PlatypusCommon->native($name) => FFI::Performance::PlatypusCommon->signature($name) );
    no strict 'refs';
    *{$name} = sub { $function->call(@_) };
  }

  # The handle functions are installed into the handle class, as methods,
  # and the same subs are exported as test_handle_<method> (see cases
  # 28-36).
  foreach my $f (FFI::Performance::PlatypusCommon->handle_functions(__PACKAGE__ . '::Handle'))
  {
    my($method, $native, $args, $ret) = @$f;
    my $function = $ffi->function( $native => $args => $ret );
    my $sub = sub { $function->call(@_) };
    no strict 'refs';
    *{__PACKAGE__ . "::Handle::$method"} = $sub;
    *{"test_handle_$method"} = $sub;
  }

  FFI::Performance::PlatypusCommon->install_helpers(__PACKAGE__);
}

1;
