use strict;
use warnings;
use Test::More;
use Cwd qw( abs_path );
use ExtUtils::Manifest qw( maniread manicopy );
use File::Temp qw( tempdir );
use Config;
use Digest::SHA;

# Incremental builds of the native fixture in foo/ (see My::LibFoo and
# My::ModuleBuild): builds a copy of the distribution in a temporary
# directory, then changes it and checks that ./Build, without a clean,
# rebuilds what changed and nothing else.  It compiles the distribution
# several times, so it only runs when FFI_PERFORMANCE_TEST_BUILD is set.

plan skip_all => 'set FFI_PERFORMANCE_TEST_BUILD=1 to test incremental builds of the native fixture'
  unless $ENV{FFI_PERFORMANCE_TEST_BUILD};
plan skip_all => 'the static fixture library is not built on MSWin32'
  if $^O eq 'MSWin32';

my $src = abs_path('.');
my $dir = tempdir( CLEANUP => 1 );
$ExtUtils::Manifest::Verbose = 0;
manicopy(maniread("$src/MANIFEST"), $dir);
chdir $dir or die "chdir $dir: $!";

# the copy must be tested, not this distribution's blib
$ENV{PERL5LIB} = join $Config{path_sep}, grep { !/\bblib\b/ } split /\Q$Config{path_sep}\E/, $ENV{PERL5LIB} // '';

sub run_ok
{
  my($name, @cmd) = @_;
  my $out = `@{[ join ' ', map { "'$_'" } @cmd ]} 2>&1`;
  ok !$?, $name or diag $out;
  $out;
}

sub build { run_ok "./Build $_[0]", $^X, 'Build' }

# The fixture libraries and the XS module, whose modification times show
# what a build rebuilt.  The shared library is named for the platform.
sub files
{
  my($shared) = grep { !/\.(a|o)$/ } glob('foo/libfoo.* foo/cygfoo-*.dll');
  my($xs) = grep { !/\.bs$/ } glob('blib/arch/auto/FFI/Performance/XS/XS.*');
  +{ shared => $shared, static => 'foo/libfoostatic.a', xs => $xs };
}
sub mtimes
{
  my $files = files();
  +{ map { $_ => (defined $files->{$_} && -e $files->{$_} ? (stat _)[9] : undef) } keys %$files };
}

# Digests of the fixture libraries and the XS module, which show what a
# build changed without relying on modification times.
sub digests
{
  my $files = files();
  +{ map { $_ => (defined $files->{$_} && -e $files->{$_} ? Digest::SHA->new(256)->addfile($files->{$_}, 'b')->hexdigest : undef) } keys %$files };
}

sub replace_text
{
  my($file, $from, $to) = @_;
  open my $in, '<', $file or die "$file: $!";
  my $text = do { local $/; <$in> };
  close $in;
  $text =~ s/\Q$from\E/$to/ or die "$from not in $file";
  open my $out, '>', $file or die "$file: $!";
  print $out $text;
  close $out;
}

# Edit a file in foo/ but keep its modification time, as an edit in the
# same second as the last build does: the build must see the new contents.
sub edit
{
  my($file, $from, $to) = @_;
  my($atime, $mtime) = (stat $file)[8,9];
  replace_text($file, $from, $to);
  utime $atime, $mtime, $file or die "utime $file: $!";
}

# Edit a file outside foo/ and push its modification time past every build
# product: Module::Build's own .xs to .c step goes by modification time.
sub edit_newer
{
  my($file, $from, $to) = @_;
  replace_text($file, $from, $to);
  my $later = time + 2;
  utime $later, $later, $file;
  sleep 3;
}

# test_zero() through the XS, Platypus and Inline bindings of the copy
sub test_zero
{
  my %got;
  foreach my $type (qw( XS PlatypusAttach Inline ))
  {
    my $out = `'$^X' -Mblib -MFFI::Performance::$type -e 'Inline->init if "$type" eq "Inline"; print test_zero()' 2>&1`;
    $got{$type} = $? ? "error: $out" : $out;
  }
  \%got;
}

# whether the shared library exports $symbol, and the static library's members
sub exports
{
  my($symbol) = @_;
  my $out = `'$^X' -MFFI::Platypus -e 'print FFI::Platypus->new( api => 2, lib => [shift] )->find_symbol(shift) ? 1 : 0' '@{[ files()->{shared} ]}' '$symbol' 2>&1`;
  die "find_symbol: $out" if $?;
  $out;
}
sub members { sort split /\n/, `ar t foo/libfoostatic.a` }

run_ok 'perl Build.PL', $^X, 'Build.PL';
build('(first build)');
my $first = mtimes();
ok defined $first->{$_}, "$_ built" for sort keys %$first;
is_deeply test_zero(), { XS => 42, PlatypusAttach => 42, Inline => 42 }, 'test_zero() is 42';

sleep 2;
build('(nothing changed)');
is_deeply mtimes(), $first, 'an unchanged build rebuilds nothing';

subtest 'source change, same modification time' => sub {
  # right after the last build, and the old modification time kept
  edit('foo/foo.c', 'test_zero(void)                { return 42; }', 'test_zero(void)                { return 43; }');
  my $before = digests();
  build('(foo.c changed)');
  my $after = digests();
  isnt $after->{$_}, $before->{$_}, "$_ rebuilt" for qw( shared static xs );
  is_deeply test_zero(), { XS => 43, PlatypusAttach => 43, Inline => 43 }, 'every binding uses the new fixture';
};

subtest 'header change, same modification time' => sub {
  # a new inline function in the header, called by the XS module, so the
  # XS module only works if it is recompiled with the new header
  edit('foo/foo.h', '#endif', "static inline int test_header_marker(void) { return 7; }\n\n#endif");
  edit_newer('lib/FFI/Performance/XS.xs', "int\ntest_zero()\n", "int\ntest_header_marker()\n\n\nint\ntest_zero()\n");
  build('(foo.h changed)');
  my $out = `'$^X' -Mblib -MFFI::Performance::XS -e 'print FFI::Performance::XS::test_header_marker()' 2>&1`;
  is $out, 7, 'the XS module was compiled with the new header';

  # only the header this time: the XS module must still be recompiled
  edit('foo/foo.h', 'return 7;', 'return 8;');
  my $before = digests();
  build('(only foo.h changed)');
  isnt digests()->{xs}, $before->{xs}, 'xs rebuilt';
  $out = `'$^X' -Mblib -MFFI::Performance::XS -e 'print FFI::Performance::XS::test_header_marker()' 2>&1`;
  is $out, 8, 'a change to the header alone recompiles the XS module';
};

subtest 'source added and removed' => sub {
  # older than every build product, so only its name gives it away
  my $file = 'foo/extra.c';
  open my $fh, '>', $file or die "$file: $!";
  print $fh "int test_extra_symbol(void) { return 5; }\n";
  close $fh;
  my $old = time - 86400;
  utime $old, $old, $file or die "utime $file: $!";

  build('(foo/extra.c added)');
  is exports('test_extra_symbol'), 1, 'the shared library exports the new function';
  ok((grep { $_ eq 'extra.o' } members()), 'the static library has the new object');

  unlink $file or die "unlink $file: $!";
  build('(foo/extra.c removed)');
  is exports('test_extra_symbol'), 0, 'the shared library no longer exports it';
  is_deeply [ members() ], [ 'array.o', 'foo.o' ], 'the static library has only the remaining objects';
  ok !-e 'foo/extra.o', 'the obsolete object is removed';
  is_deeply test_zero(), { XS => 43, PlatypusAttach => 43, Inline => 43 }, 'every binding still works';
};

# The build notes record how the fixture and XS were built, for the
# benchmark report: they change with a build that makes them, and not
# with one that finds them up to date, even if the compiler has changed in
# place since (simulated by a shim whose --version output changes).
subtest 'build notes follow the build that made each product' => sub {
  my $cc = $Config{cc};
  plan skip_all => "cc is not a bare command name: $cc" unless $cc =~ /^[\w.+-]+$/;
  my($real) = grep { -x } map { "$_/$cc" } split /\Q$Config{path_sep}\E/, $ENV{PATH};
  plan skip_all => "$cc is not in PATH" unless $real;
  my $shim = tempdir( CLEANUP => 1 );
  open my $fh, '>', "$shim/$cc" or die "$shim/$cc: $!";
  print $fh qq{#!/bin/sh\nif [ "\$1" = "--version" ]; then echo "\$FFI_PERFORMANCE_TEST_CC_VERSION"; exit 0; fi\nexec '$real' "\$@"\n};
  close $fh;
  chmod 0755, "$shim/$cc" or die "chmod: $!";
  local $ENV{PATH} = join $Config{path_sep}, $shim, $ENV{PATH};

  my $notes = sub {
    my $out = `'$^X' -Iinc -MModule::Build -e 'my \$mb = Module::Build->current; print join "|", map { (\$mb->notes(\$_) || {})->{cc_version} // "none" } qw( libfoo_build xs_build )' 2>&1`;
    die "notes: $out" if $?;
    $out;
  };

  local $ENV{FFI_PERFORMANCE_TEST_CC_VERSION} = 'shim one';
  edit('foo/array.c', '#define MIX', "/* shim */\n#define MIX");
  build('(foo/array.c changed, compiler one)');
  is $notes->(), 'shim one|shim one', 'a build records its compiler';

  $ENV{FFI_PERFORMANCE_TEST_CC_VERSION} = 'shim two';
  my $before = mtimes();
  sleep 2;
  build('(nothing changed, compiler two)');
  is_deeply mtimes(), $before, 'nothing is rebuilt';
  is $notes->(), 'shim one|shim one', 'so the record of the build that made them is kept';

  edit('foo/array.c', '/* shim */', '/* shim, again */');
  build('(foo/array.c changed, compiler two)');
  is $notes->(), 'shim two|shim two', 'a rebuild records the new compiler';
};

subtest 'compiler configuration change' => sub {
  # every environment override ExtUtils::CBuilder honors changes the
  # fingerprint (without building)
  my $fingerprint = sub {
    my $out = `'$^X' -Iinc -MMy::LibFoo -e 'print My::LibFoo->fingerprint' 2>&1`;
    die "fingerprint: $out" if $?;
    $out;
  };
  my $base = $fingerprint->();
  foreach my $var (qw( CC CFLAGS CXX CXXFLAGS LD LDFLAGS ))
  {
    local $ENV{$var} = $var =~ /FLAGS/ ? '-DFFI_PERFORMANCE_TEST_UNUSED' : 'ffi-performance-test-tool';
    isnt $fingerprint->(), $base, "$var changes the fingerprint";
  }
  is $fingerprint->(), $base, 'and the fingerprint is stable without them';

  # a C flag that changes what the fixture returns, then a build with it,
  # and a build without it, neither after a clean
  edit('foo/foo.c', 'test_zero(void)                { return 43; }',
       "test_zero(void)\n{\n#ifdef FFI_PERFORMANCE_TEST_ZERO\n  return FFI_PERFORMANCE_TEST_ZERO;\n#endif\n  return 43;\n}");
  build('(foo.c can be configured by a flag)');
  is_deeply test_zero(), { XS => 43, PlatypusAttach => 43, Inline => 43 }, 'test_zero() is 43 without the flag';

  {
    local $ENV{CFLAGS} = '-DFFI_PERFORMANCE_TEST_ZERO=44';
    my $before = digests();
    build('(with CFLAGS=-DFFI_PERFORMANCE_TEST_ZERO=44)');
    my $after = digests();
    isnt $after->{$_}, $before->{$_}, "$_ rebuilt" for qw( shared static xs );
  }
  is_deeply test_zero(), { XS => 44, PlatypusAttach => 44, Inline => 44 }, 'every binding uses the fixture built with the new CFLAGS';

  build('(without CFLAGS again)');
  is_deeply test_zero(), { XS => 43, PlatypusAttach => 43, Inline => 43 }, 'and the one built without them after that';
};

foreach my $missing (qw( shared static ))
{
  subtest "missing $missing library" => sub {
    my $file = files()->{$missing};
    unlink $file or die "unlink $file: $!";
    build("($file removed)");
    ok -e $file, "$file rebuilt";
    is_deeply test_zero(), { XS => 43, PlatypusAttach => 43, Inline => 43 }, 'every binding still works';
  };
}

subtest clean => sub {
  my $files = files();
  run_ok './Build clean', $^X, 'Build', 'clean';
  ok !-e $files->{$_}, "$files->{$_} removed" for qw( shared static );
  run_ok 'perl Build.PL', $^X, 'Build.PL';
  build('(after clean)');
  is_deeply test_zero(), { XS => 43, PlatypusAttach => 43, Inline => 43 }, 'every binding works after a clean build';
};

chdir '/';
done_testing;
