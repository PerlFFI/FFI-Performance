package FFI::Performance::PlatypusSl;

use strict;
use warnings;
use FFI::Platypus;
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

my $ffi = FFI::Platypus->new;
$ffi->lib($lib);

my $test1 = $ffi->function(test1 => ['int'] => 'int');
my $test2 = $ffi->function(test2 => ['string'] => 'string');
my $test3 = $ffi->function(test3 => ['int','int','int','int','int','int','int','int','int','int'] => 'int');
my $test4 = $ffi->function(test4 => ['int*', 'int*'] => 'int');
my $test5 = $ffi->function(test5 => ['int', 'int[]'] => 'int');

sub test1 { $test1->call(@_) }
sub test2 { $test2->call(@_) }
sub test3 { $test3->call(@_) }
sub test4 { $test4->call(@_) }
sub test5 { $test5->call(@_) }

# The other signatures, called through function objects the same way.
{
  my $ffi2 = FFI::Performance::PlatypusCommon->ffi;
  foreach my $name (@FFI::Performance::PlatypusCommon::FUNCTIONS)
  {
    my $function = $ffi2->function( $name => FFI::Performance::PlatypusCommon->signature($name) );
    no strict 'refs';
    *{$name} = sub { $function->call(@_) };
  }
  FFI::Performance::PlatypusCommon->install_helpers(__PACKAGE__);
}

1;
