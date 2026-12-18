package FFI::Performance::AffixCommon;

use strict;
use warnings;
use B ();
use Cwd qw( abs_path );
use FFI::CheckLib qw( find_lib );

# Shared loader for FFI::Performance::Affix and FFI::Performance::AffixNoFast.
#
# Each variant is installed under _affix/<variant> by "./Build affix".  Both
# provide the package Affix, so only one variant can be loaded per process;
# bin/ffi-performance-benchmark runs every implementation in its own process.

our $VARIANT;     # which variant is loaded in this process
our %DISPATCH;    # test name => 'fast' | 'generic'

sub load
{
  my($class, $variant) = @_;

  die "Affix variant $VARIANT is already loaded in this process, cannot also load $variant"
    if defined $VARIANT && $VARIANT ne $variant;
  return if defined $VARIANT;

  my $dir = abs_path("_affix/$variant/lib/perl5");
  die "Affix variant $variant is not built (run ./Build affix)"
    unless defined $dir && -d $dir;

  require lib;
  lib->import($dir);
  require Affix;

  die "loaded Affix from $INC{'Affix.pm'}, expected it under $dir"
    unless index($INC{'Affix.pm'}, $dir) == 0;

  $VARIANT = $variant;
}

sub bind
{
  my($class, $pkg) = @_;

  my $lib = find_lib lib => 'foo', libpath => 'foo';
  die "no such library $lib" unless defined $lib && -e $lib;

  my $Int     = Affix::Int();
  my $String  = Affix::String();
  my $IntPtr  = Affix::Pointer([$Int]);

  my %sig = (
    test1 => [ [ $Int ]               => $Int    ],
    test2 => [ [ $String ]            => $String ],
    test3 => [ [ ($Int) x 10 ]        => $Int    ],
    test4 => [ [ $IntPtr, $IntPtr ]   => $Int    ],
    test5 => [ [ $Int, $IntPtr ]      => $Int    ],
  );

  require FFI::Platypus;
  my $ffi = FFI::Platypus->new( api => 2, lib => [$lib] );

  foreach my $name (sort keys %sig)
  {
    Affix::affix($lib, [ $name => "${pkg}::$name" ], @{ $sig{$name} });

    # A specialized XSUB stores the native function address in CvXSUBANY;
    # the generic dispatch path stores its Affix struct there instead.
    my $any = B::svref_2object(\&{"${pkg}::$name"})->XSUBANY;
    $DISPATCH{$name} = $any == $ffi->find_symbol($name) ? 'fast' : 'generic';
  }
}

sub dispatch { %DISPATCH }

1;
