package My::LibFoo;

use strict;
use warnings;
use autodie qw( system );
use File::Spec;
use ExtUtils::CBuilder;
use FindBin ();
use Alien::FFI;
use File::Copy qw( move );
use Config;
use Text::ParseWords qw( shellwords );
use File::chdir;
use Digest::SHA;

my $root = $FindBin::Bin;

# The native benchmark fixture: every .c and .h file in foo/.
sub sources
{
  opendir my $dh, File::Spec->catdir($root, 'foo') or die "unable to open foo: $!";
  my @list = sort map { File::Spec->catfile($root, 'foo', $_) } grep /\.[ch]$/, readdir $dh;
  closedir $dh;
  @list;
}

# The shared library, as FFI::CheckLib finds it for each platform's naming.
sub shared_lib
{
  if($^O eq 'MSWin32')
  {
    return File::Spec->catfile($root, 'foo', 'libfoo.dll');
  }
  my $dll = $_[0]->cbuilder->lib_file(File::Spec->catfile($root, 'foo', 'libfoo.o'));
  $dll =~ s{libfoo\.dll$}{cygfoo-1.dll} if $^O eq 'cygwin';
  $dll;
}

# The static libraries: libfoostatic is what XS and Inline link against.
sub static_libs
{
  return () if $^O eq 'MSWin32';
  map { File::Spec->catfile($root, 'foo', $_) } qw( libfoo.a libfoostatic.a );
}

sub artifacts { ($_[0]->shared_lib, $_[0]->static_libs) }

# The ExtUtils::CBuilder that builds the fixture.
sub cbuilder { ExtUtils::CBuilder->new }

# The compiler and linker configuration the fixture is built with, as
# key/value pairs: ExtUtils::CBuilder's effective configuration, which is
# all of %Config with its documented environment overrides (CC, CFLAGS, CXX,
# CXXFLAGS, LD and LDFLAGS) applied, so cc, ccflags, optimize, cccdlflags,
# ld, lddlflags, shrpenv and the rest are all included.  If its internals
# ever change, %Config and those variables themselves are used instead.
sub build_config
{
  my($class) = @_;
  my $config = $class->cbuilder->{config};
  return %$config if ref $config eq 'HASH' && %$config;
  (%Config, map { ("ENV:$_" => $ENV{$_}) } qw( CC CFLAGS CXX CXXFLAGS LD LDFLAGS ));
}

# What a benchmark report lists of how something was built: the compiler
# and linker settings of an ExtUtils::CBuilder configuration (by default
# the fixture's, from build_config).  Kept in the Module::Build notes:
# libfoo_build for the fixture, with the libffi flags and Alien::FFI it
# used, after each successful build, and xs_build for the XS module.
sub build_summary
{
  my($class, %config) = @_;
  %config = $class->build_config unless %config;
  my %summary = map { ($_ => $config{$_}) } grep { defined $config{$_} } qw( cc ccflags optimize ld lddlflags );
  # the compiler's own report of its version, which %Config's gccversion
  # (the compiler perl was built with) need not be
  my($version) = grep { /\S/ } `$config{cc} --version 2>&1`;
  chomp $version if defined $version;
  $summary{cc_version} = $? == 0 && defined $version ? $version : 'unknown version';
  \%summary;
}

sub libfoo_summary
{
  my($class) = @_;
  my $summary = $class->build_summary;
  $summary->{libffi_cflags} = Alien::FFI->cflags;
  $summary->{libffi_libs}   = Alien::FFI->libs;
  $summary->{alien_ffi}     = join ' ', grep { defined } 'Alien::FFI', $Alien::FFI::VERSION, Alien::FFI->install_type, 'libffi', Alien::FFI->version;
  $summary;
}

# A digest of everything the fixture is built from: the name and contents
# of every source and header in foo/, the compiler and linker configuration
# (see build_config), the flags for libffi, and this file, which holds the
# build steps.  Contents, not modification times, so an edit in the same
# second as the last build is seen; names, so an added, removed or renamed
# file is seen.
sub fingerprint
{
  my($class) = @_;
  my $sha = Digest::SHA->new(256);
  my $add = sub { $sha->add(join('', map { defined $_ ? length($_) . ":$_" : '-' } @_), "\n") };

  my %config = $class->build_config;
  $add->(config => $_, $config{$_}) for sort keys %config;
  $add->(platform => $^O);
  $add->(libffi => Alien::FFI->cflags, Alien::FFI->libs);
  $add->(recipe => (File::Spec->splitpath(__FILE__))[2]);
  $sha->addfile(__FILE__, 'b');

  foreach my $file ($class->sources)
  {
    my $name = (File::Spec->splitpath($file))[2];
    $add->(file => $name, -s $file);
    $sha->addfile($file, 'b');
  }
  $sha->hexdigest;
}

# True if every artifact exists and was built from the current fingerprint,
# which is kept in the Module::Build notes after each successful build.
sub up_to_date
{
  my($class, $mb) = @_;
  return 0 if grep { !-e } $class->artifacts;
  my $built = $mb->notes('libfoo_fingerprint');
  defined $built && $built eq $class->fingerprint;
}

sub build_libfoo
{
  my $class = shift;
  my $mb = shift;
  
  my $b = $class->cbuilder;

  # forget the last build until this one succeeds, and remove objects of
  # sources that may no longer exist
  my $fingerprint = $class->fingerprint;
  $mb->notes(libfoo_fingerprint => undef);
  $mb->notes(libfoo_build => undef);
  unlink glob(File::Spec->catfile($root, 'foo', '*.o')), glob(File::Spec->catfile($root, 'foo', '*.obj'));
  
  # every object depends on every header, so a change to any source
  # rebuilds them all; the fixture is small
  my @obj = map {
    $b->compile(
      source => $_,
      include_dirs => [
        File::Spec->catdir($root, 'include'),
      ],
      extra_compiler_flags => Alien::FFI->cflags,
    );
  } grep /\.c$/, $class->sources;
  
  if($^O ne 'MSWin32')
  {
    my $dll = $b->link(
      lib_file => $b->lib_file(File::Spec->catfile($root, 'foo', 'libfoo.o')),
      objects  => \@obj,
      extra_linker_flags => Alien::FFI->libs,
    );
    
    if($^O eq 'cygwin')
    {
      my $old = $dll;
      my $new = $class->shared_lib;
      move($old => $new) || die "unable to copy $old => $new $!";
    }
  }
  else
  {
    # On windows we can't depend on MM::CBuilder to make the .dll file because it creates dlls
    # that export only one symbol (which is used for bootstrapping XS modules).
    my $dll = $class->shared_lib;
    $dll =~ s{\\}{/}g;
    my @cmd;
    my $cc = $Config{cc};
    if($cc !~ /cl(\.exe)?$/)
    {
      my $lddlflags = $Config{lddlflags};
      $lddlflags =~ s{\\}{/}g;
      @cmd = ($cc, shellwords($lddlflags), -o => $dll, "-Wl,--export-all-symbols", @obj);
    }
    else
    {
      @cmd = ($cc, @obj, '/link', '/dll', '/out:' . $dll);
    }
    run(@cmd);
  }
  
  local $CWD = 'foo';

  if($^O ne 'MSWin32')
  {
    # ar q appends, so remove the old archives first: a rebuild must not
    # leave an obsolete member in front of the new one
    my @members = map { (File::Spec->splitpath($_))[2] } @obj;
    run(qw( rm -f libfoo.a libfoostatic.a ));
    run(qw( ar -cvq libfoo.a ), @members);
    run(qw( ranlib libfoo.a              ));
    run(qw( cp libfoo.a libfoostatic.a   ));
  }
  else
  {
    die "TODO";
  }

  $mb->notes(libfoo_build => $class->libfoo_summary);
  $mb->notes(libfoo_fingerprint => $fingerprint);
}

sub run
{
  my(@cmd) = @_;
  print "@cmd\n";
  system @cmd;
}

1;
