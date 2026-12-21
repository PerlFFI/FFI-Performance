use strict;
use warnings;
use Test::More;
use Cwd qw( abs_path );
use FFI::Performance::Worker;
use FFI::Performance::AffixCommon;

# FFI::Performance::Worker runs each implementation in a fresh Perl process.
# The failure and output handling are tested through the benchmark script
# in t/benchmark.t; this tests the processes themselves.

use lib 't/lib';
use TestCapture qw( capture );

# a path with / separators, for patterns
sub slashes { (my $p = $_[0]) =~ s{\\}{/}g; $p }

subtest 'each worker is a separate process' => sub {
  my %pid;
  foreach my $type (qw( FakeGood XS PlatypusAttach ))
  {
    my $r = FFI::Performance::Worker->run( type => $type, mode => 'check', cases => [ 1 ] );
    is $r->{failed}, undef, "$type: no failure";
    is_deeply $r->{supported}, { 1 => 1 }, "$type: case 01 checked";
    ok $r->{pid}, "$type: reports its process id";
    isnt $r->{pid}, $$, "$type: not this process";
    $pid{$r->{pid}}++;
  }
  is scalar(keys %pid), 3, 'three workers, three processes';
};

subtest 'time mode' => sub {
  my $r = FFI::Performance::Worker->run( type => 'FakeGood', mode => 'time', iterations => 10, cases => [ 1, 7 ] );
  is $r->{failed}, undef, 'no failure';
  is_deeply [ sort { $a <=> $b } keys %{ $r->{results} } ], [ 1, 7 ], 'only the selected cases are timed';
  isa_ok $r->{results}->{1}, 'Benchmark';
  is $r->{results}->{1}->iters, 10, 'for the given number of iterations';
};

subtest 'loaded XS libraries are reported' => sub {
  my $r = FFI::Performance::Worker->run( type => 'PlatypusAttach', mode => 'check', cases => [ 1 ] );
  ok( (grep { slashes($_) =~ m{auto/FFI/Platypus/Platypus\.[^/]+$} } @{ $r->{xs} }), 'the Platypus XS library' );
  like slashes($r->{versions}->[0]), qr{^FFI::Platypus \S+ \(.*; XS .*auto/FFI/Platypus/Platypus\.[^/]+\)$}, 'and in its version line';
};

subtest 'the libffi a worker loaded' => sub {
  my $platypus = FFI::Performance::Worker->run( type => 'PlatypusAttach', mode => 'check', cases => [ 1 ] );
  my $xs       = FFI::Performance::Worker->run( type => 'XS',             mode => 'check', cases => [ 1 ] );
  unless(-r '/proc/self/maps')
  {
    is $platypus->{libffi}, undef, 'not ascertainable without /proc/self/maps';
    return;
  }
  # any number of libffi may be mapped (by any module), and Platypus may
  # link one statically, or an old one without ffi_get_version
  my $entry = qr{\(libffi (?:\d\S*|, version unknown)\)};
  like slashes($_), qr{^/\S*libffi\S* $entry$}, "Platypus: mapped $_" for @{ $platypus->{libffi}->{mapped} };
  like slashes($platypus->{libffi}->{platypus}), qr{^(?:/\S*libffi\S* $entry|statically linked into \S+ $entry|not ascertainable: .+)$},
    'Platypus: the libffi it calls';
  is $xs->{libffi}->{platypus}, undef, 'XS: no Platypus libffi';
};

# A shared library with a static libffi linked in, as a Platypus built
# against a static libffi has, in three forms: exporting libffi's symbols,
# exporting ffi_call but not ffi_get_version (as libffi before 3.5, or with
# hidden symbols), and exporting neither.  Each is loaded in this process,
# where FFI::Platypus has its own libffi mapped too.
subtest 'a statically linked libffi' => sub {
  plan skip_all => 'needs /proc/self/maps and GNU ld version scripts' unless $^O eq 'linux' && -r '/proc/self/maps';
  require Alien::FFI;
  require FFI::Platypus;
  require File::Temp;
  require Config;
  my($archive) = grep { -f } map { "$_/libffi.a" } map { /^-L(.*)/ ? $1 : () } split ' ', Alien::FFI->libs;
  plan skip_all => 'no static libffi from Alien::FFI' unless $archive;
  my $dir = File::Temp::tempdir( CLEANUP => 1 );
  open my $fh, '>', "$dir/stub.c" or die "$dir/stub.c: $!";
  print $fh "int ffi_performance_stub(void) { return 1; }\n";
  close $fh;

  my %lib;
  foreach my $form ([ full => undef ], [ noversion => 'ffi_call; ffi_performance_stub;' ], [ hidden => 'ffi_performance_stub;' ])
  {
    my($name, $exports) = @$form;
    my @script;
    if(defined $exports)
    {
      open my $vs, '>', "$dir/$name.map" or die "$dir/$name.map: $!";
      print $vs "{ global: $exports local: *; };\n";
      close $vs;
      @script = ("-Wl,--version-script=$dir/$name.map");
    }
    my $so = "$dir/lib$name.so";
    my $out = `$Config::Config{cc} -shared -fPIC -o '$so' '$dir/stub.c' -Wl,--whole-archive '$archive' -Wl,--no-whole-archive @script 2>&1`;
    plan skip_all => "unable to link a static libffi into a shared library: $out" if $?;
    $lib{$name} = $so;
  }

  # keep each loaded while it is looked at
  my @keep = map { my $ffi = FFI::Platypus->new( api => 2, lib => [$_] ); $ffi->find_symbol('ffi_performance_stub') or die "$_ not loaded"; $ffi } values %lib;
  my @maps = FFI::Performance::Worker::_maps();
  # libffi before 3.5 has no ffi_get_version, so an older archive gives
  # an unknown version even with every symbol exported
  my $has_version = FFI::Platypus->new( api => 2, lib => [ $lib{full} ] )->find_symbol('ffi_get_version');
  if($has_version)
  {
    like FFI::Performance::Worker::_platypus_libffi($lib{full}, \@maps), qr{^statically linked into \Q$lib{full}\E \(libffi \d\S*\)$},
      'statically linked, with its version';
  }
  else
  {
    is FFI::Performance::Worker::_platypus_libffi($lib{full}, \@maps), "statically linked into $lib{full} (libffi, version unknown)",
      'statically linked, from a libffi without ffi_get_version';
  }
  is FFI::Performance::Worker::_platypus_libffi($lib{noversion}, \@maps), "statically linked into $lib{noversion} (libffi, version unknown)",
    'statically linked, without ffi_get_version';
  is FFI::Performance::Worker::_platypus_libffi($lib{hidden}, \@maps), "not ascertainable: ffi_call is not visible through $lib{hidden}",
    'statically linked and hidden';
  ok !(grep { m{/lib(?:full|noversion|hidden)\.so} } map { $_->[2] } grep { $_->[2] =~ m{/libffi[^/]*\.so} } @maps),
    'none of them listed as a mapped libffi';
};

subtest 'a worker that fails to load' => sub {
  my $r = FFI::Performance::Worker->run( type => 'FakeBroken', mode => 'check' );
  like $r->{failed}, qr/unable to load FFI::Performance::FakeBroken: FakeBroken refuses to load/, 'reported as a failure';
  ok $r->{pid}, 'from the worker';
};

# The two Affix builds provide the same package and XS library, so each
# must load its own build, in its own process, and never the other.
my %affix = ( Affix => 'plain', AffixNoFast => 'nofast' );
subtest 'Affix builds' => sub {
  plan skip_all => 'Affix not built (run ./Build affix)'
    unless -d '_affix/plain' && -d '_affix/nofast';

  my %pid;
  foreach my $type (sort keys %affix)
  {
    my $variant = $affix{$type};
    my $dir = abs_path("_affix/$variant");
    my $other = abs_path("_affix/" . ($variant eq 'plain' ? 'nofast' : 'plain'));
    my $r = FFI::Performance::Worker->run( type => $type, mode => 'check', cases => [ 1 ] );
    is $r->{failed}, undef, "$type: no failure";
    my @xs = grep { slashes($_) =~ m{auto/Affix/Affix\.[^/]+$} } @{ $r->{xs} };
    is scalar(@xs), 1, "$type: one Affix XS library loaded";
    ok +FFI::Performance::AffixCommon->path_within($xs[0], $dir), "$type: from _affix/$variant";
    ok !FFI::Performance::AffixCommon->path_within($xs[0], $other), "$type: not from the other build";
    my @fast = grep { $r->{dispatch}->{$_} eq 'fast' } keys %{ $r->{dispatch} };
    if($variant eq 'plain') { ok scalar(@fast), "$type: uses specialized XSUBs" }
    else                    { is scalar(@fast), 0, "$type: uses no specialized XSUBs" }
    $pid{$r->{pid}}++;
  }
  is scalar(keys %pid), 2, 'in two processes';

  # and one process refuses to load both
  my($status, $out) = capture([ $^X, (map { "-I$_" } grep { !ref } @INC), '-e',
                                 'require FFI::Performance::Affix; require FFI::Performance::AffixNoFast' ]);
  isnt $status, 0, 'loading both builds in one process fails';
  like $out, qr/Affix variant plain is already loaded in this process, cannot also load nofast/, 'with the reason';
};

done_testing;
