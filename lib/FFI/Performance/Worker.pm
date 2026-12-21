package FFI::Performance::Worker;

use strict;
use warnings;
use Config;
use File::Spec;
use File::Temp qw( tempdir );
use IO::Handle;
use Storable qw( nstore retrieve );
use FFI::Performance::Cases ();

# Runs one benchmark implementation in a fresh Perl process.  See the POD.

our $VERSION = '0.01';

# The modules whose versions, paths and XS libraries the report lists.
our @REPORTED_MODULES = qw( FFI::Platypus Affix FFI::Raw Inline::C );

#
# parent side
#

sub run
{
  my($class, %args) = @_;

  defined $args{$_} or die "FFI::Performance::Worker->run: no $_" for qw( type mode );
  my $dir    = tempdir( CLEANUP => 1 );
  my $result = File::Spec->catfile($dir, 'result');

  my @args = (
    type   => $args{type},
    mode   => $args{mode},
    result => $result,
    (defined $args{iterations} ? (iterations => $args{iterations}) : ()),
    (defined $args{cases}      ? (cases => join(',', @{ $args{cases} })) : ()),
  );

  my @cmd = (
    $^X,
    (map { "-I$_" } grep { !ref } @INC),
    '-MFFI::Performance::Worker',
    '-e', 'FFI::Performance::Worker->main(@ARGV)',
    '--',
    map { "$args[$_*2]=$args[$_*2+1]" } 0 .. $#args/2,
  );

  # The worker starts with standard output already sent to standard error,
  # so even output from perl's own startup (a module loaded through
  # PERL5OPT, for example) never reaches this process's standard output.
  $_->flush for \*STDOUT, \*STDERR;
  open my $save_out, '>&', \*STDOUT or die "unable to save STDOUT: $!";
  open STDOUT, '>&', \*STDERR or die "unable to redirect STDOUT: $!";
  system { $cmd[0] } @cmd;
  my $status = $?;
  open STDOUT, '>&', $save_out or die "unable to restore STDOUT: $!";

  my $failed;
  if($status == -1)
  {
    $failed = "unable to start $^X: $!";
  }
  elsif($status & 127)
  {
    my $signo = $status & 127;
    my $name  = (split ' ', $Config{sig_name} // '')[$signo] // '?';
    $failed = "killed by signal $signo (SIG$name)";
  }
  elsif($status >> 8)
  {
    $failed = "worker exited with status @{[ $status >> 8 ]}";
  }
  elsif(!-e $result)
  {
    $failed = 'worker exited without writing results';
  }
  return { failed => $failed } if defined $failed;

  # the results are Benchmark objects
  require Benchmark if $args{mode} eq 'time';
  my $data = eval { retrieve($result) };
  return { failed => "unable to read results from worker: @{[ $@ || 'not a hash' ]}" }
    unless ref $data eq 'HASH';
  chomp $data->{failed} if defined $data->{failed};
  $data;
}

#
# worker side
#

sub main
{
  my($class, @argv) = @_;

  # Only the result file carries data to the parent: anything the
  # implementation or its toolchain prints goes to standard error.  run()
  # already starts the worker that way; this covers a worker started
  # directly.
  open STDOUT, '>&', \*STDERR or die "unable to redirect STDOUT: $!";

  my %args = map { /^([^=]+)=(.*)$/s ? ($1 => $2) : die "bad worker argument: $_\n" } @argv;
  die "no result file\n" unless defined $args{result};

  my $data = eval { $class->work(%args) } // { failed => $@ || 'unknown error' };
  $data->{pid} = $$;

  # written whole, then renamed, so the parent never reads a partial file
  my $tmp = "$args{result}.tmp";
  nstore($data, $tmp) or die "unable to write $tmp\n";
  rename $tmp, $args{result} or die "unable to rename $tmp: $!\n";
  exit 0;
}

sub work
{
  my($class, %args) = @_;

  my $mode = $args{mode} // '';
  die "bad mode: $mode\n" unless $mode =~ /^(time|check)$/;

  my @cases = @FFI::Performance::Cases::CASES;
  if(defined $args{cases})
  {
    my %want = map { $_ + 0 => 1 } split /,/, $args{cases};
    @cases = grep { $want{ case_number($_) } } @cases;
  }

  my $type    = $args{type};
  my $package = FFI::Performance::Cases->load($type);

  my(%results, %supported, %unsupported);
  if($mode eq 'time')
  {
    die "no iterations\n" unless ($args{iterations} // '') =~ /^[1-9][0-9]*$/;
    require Benchmark;
  }
  foreach my $case (@cases)
  {
    my $num = case_number($case);
    my $prepared = FFI::Performance::Cases->prepare($type, $package, $case);
    if(defined $prepared->{unsupported})
    {
      $unsupported{$num} = $prepared->{unsupported};
      next;
    }
    $supported{$num} = 1;
    $results{$num} = Benchmark::timeit($args{iterations}, $prepared->{code}) if $mode eq 'time';
  }

  my %data = (
    supported   => \%supported,
    unsupported => \%unsupported,
    versions    => [ module_versions() ],
    xs          => [ @DynaLoader::dl_shared_objects ],
    libffi      => loaded_libffi(),
  );
  $data{results} = \%results if $mode eq 'time';
  if(my $dispatch = "FFI::Performance::$type"->can('dispatch'))
  {
    $data{dispatch} = { $dispatch->() };
  }
  \%data;
}

# The libffi this process actually uses, which need not be the one
# Alien::FFI reports now (a module may have been built against another, or
# link the system libffi).  Returns undef where this cannot be found out
# (no /proc/self/maps), otherwise a hash reference:
#
#   mapped    every libffi shared library mapped into the process, by
#             whichever module loaded it: "PATH (libffi VERSION)"
#   platypus  if FFI::Platypus is loaded, the libffi resolved through its
#             XS library: the file holding the ffi_call that a lookup
#             through the XS library's handle finds, which is a mapped
#             libffi or, statically linked, the XS library itself; or why
#             that cannot be found out.  This is a best-effort lookup, not
#             proof of where the XS library's own calls bind: symbol
#             interposition can bind them elsewhere.
#
# The version is libffi's own ffi_get_version, called through FFI::Platypus
# when it is already loaded (so this loads nothing new); libffi before 3.5
# has no ffi_get_version, and a static libffi may not export it, so a
# version can be unknown.
sub loaded_libffi
{
  my @maps = _maps();
  return undef unless @maps;

  my %seen;
  my @mapped = grep { !$seen{$_}++ } map { $_->[2] } grep { $_->[2] =~ m{/libffi[^/]*\.so[^/]*$} } @maps;
  my %info = ( mapped => [ map { "$_ (" . _libffi_label($_) . ')' } @mapped ] );

  if($INC{'FFI/Platypus.pm'})
  {
    my @xs = xs_libraries('FFI::Platypus');
    $info{platypus} = @xs ? join('; ', map { _platypus_libffi($_, \@maps) } @xs) : 'not ascertainable: no FFI::Platypus XS library found';
  }
  \%info;
}

# [ low address, high address, path ] for each mapped file
sub _maps
{
  open my $fh, '<', '/proc/self/maps' or return ();
  no warnings 'portable';   # 64-bit addresses on a 64-bit perl
  my @maps = map { m{^([0-9a-f]+)-([0-9a-f]+)\s+\S+\s+\S+\s+\S+\s+\S+\s+(/.*?)\s*$} ? [ hex $1, hex $2, $3 ] : () } <$fh>;
  close $fh;
  @maps;
}

sub _platypus_libffi
{
  my($xs, $maps) = @_;
  my $address = eval { FFI::Platypus->new( api => 2, lib => [$xs] )->find_symbol('ffi_call') };
  return "not ascertainable: ffi_call is not visible through $xs" unless $address;
  my($region) = grep { $address >= $_->[0] && $address < $_->[1] } @$maps;
  return "not ascertainable: ffi_call (through $xs) is not in a mapped file" unless $region;
  my $path = $region->[2];
  require Cwd;
  my $same = (Cwd::abs_path($path) // $path) eq (Cwd::abs_path($xs) // $xs);
  $same ? "statically linked into $xs (" . _libffi_label($xs) . ')'
        : "$path (" . _libffi_label($path) . ')';
}

sub _libffi_label
{
  my $version = libffi_version($_[0]);
  defined $version ? "libffi $version" : 'libffi, version unknown';
}

sub libffi_version
{
  my($lib) = @_;
  return undef unless $INC{'FFI/Platypus.pm'};
  my $version = eval {
    my $ffi = FFI::Platypus->new( api => 2, lib => [$lib] );
    $ffi->find_symbol('ffi_get_version')
      ? $ffi->function( ffi_get_version => [] => 'string' )->call
      : undef;
  };
  $version;
}

# the number a case's name starts with, as a number
sub case_number { my($num) = $_[0]->{name} =~ /^(\d+)/; $num + 0 }

# "Module version (path; XS library)" for each reported module loaded here
sub module_versions
{
  my @versions;
  foreach my $module (@REPORTED_MODULES)
  {
    (my $file = "$module.pm") =~ s{::}{/}g;
    next unless $INC{$file};
    no strict 'refs';
    my $version = ${"${module}::VERSION"} // 'unknown';
    my $where = join '; ', $INC{$file}, map { "XS $_" } xs_libraries($module);
    push @versions, "$module $version ($where)";
  }
  @versions;
}

# the XS libraries loaded in this process for $module
sub xs_libraries
{
  my($module) = @_;
  my @parts = split /::/, $module;
  my $tail  = join '/', 'auto', @parts, $parts[-1];
  grep { my $f = $_; $f =~ s{\\}{/}g; $f =~ m{/\Q$tail\E\.[^/]+$} } @DynaLoader::dl_shared_objects;
}

1;

__END__

=encoding utf8

=head1 NAME

FFI::Performance::Worker - run a benchmark implementation in its own Perl process

=head1 SYNOPSIS

 use FFI::Performance::Worker;

 my $result = FFI::Performance::Worker->run(
   type       => 'PlatypusAttach',
   mode       => 'time',          # or 'check'
   iterations => 1_000_000,
   cases      => [ 1, 22, 27 ],   # optional: case numbers
 );

=head1 DESCRIPTION

C<bin/ffi-performance-benchmark> and F<t/cases.t> load each implementation
in a fresh Perl process, started from the same interpreter (C<$^X>) with
the same library paths (every entry of C<@INC> passed as C<-I>), so that
implementations never share native libraries or process state.  This
matters most for Affix and AffixNoFast, two builds of the same Affix
package and XS library.  A new process, rather than C<fork>, also works
where C<fork> is emulated, as on native Windows.

The worker loads the implementation, prepares (and checks) the selected
cases from L<FFI::Performance::Cases> and, in C<time> mode, times them.
Timing happens only in the worker.  Its result is written with
L<Storable>'s C<nstore> to a file named in its arguments, written whole
and then renamed, and read back by the parent.  The worker is started with
its standard output already sent to standard error, so diagnostics printed
by perl's startup, an implementation or its toolchain (Inline's compiler
output, for example) never mix with the results or with the parent's
report.

C<run> waits for the worker and returns a hash reference.  If the worker
could not be started, was killed by a signal, exited with a non-zero
status, or exited without writing its results, it is

 { failed => $reason }

Otherwise it has

=over 4

=item failed

the error, if the implementation failed to load or a case failed its check

=item supported, unsupported

case number => 1, and case number => reason

=item results

in C<time> mode, case number => L<Benchmark> object

=item versions

C<"Module version (path; XS library)"> for each FFI module loaded

=item xs

every XS library loaded in the worker

=item libffi

undef where it cannot be found out (no F</proc/self/maps>), otherwise
C<mapped>, C<"PATH (libffi VERSION)"> for every libffi shared library
mapped into the worker by any module, and, if FFI::Platypus is loaded,
C<platypus>, the libffi that looking up C<ffi_call> through its XS library
finds (or why that is not ascertainable): a best-effort lookup, as symbol
interposition can bind the XS library's own calls elsewhere

=item dispatch

function => C<fast> or C<generic>, for implementations that report which
dispatch path each binding uses (Affix and AffixNoFast)

=item pid

the worker's process id

=back

=cut
