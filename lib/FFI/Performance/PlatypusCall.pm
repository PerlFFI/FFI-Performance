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
);

# test4 writes back through its pointers: the benchmark treats losing this
# as a failure (see case 06 in FFI::Performance::Cases).
our $WRITEBACK = 1;

{
  my $ffi = FFI::Performance::PlatypusCommon->ffi;
  foreach my $name (@FFI::Performance::PlatypusCommon::FUNCTIONS)
  {
    my $function = $ffi->function( $name => FFI::Performance::PlatypusCommon->signature($name) );
    no strict 'refs';
    *{$name} = sub { $function->call(@_) };
  }
  FFI::Performance::PlatypusCommon->install_helpers(__PACKAGE__);
}

1;
