package My::ModuleBuild;

use strict;
use warnings;
use My::LibFoo;
use base qw( Module::Build );

# The native fixture in foo/ is rebuilt by every ./Build, ./Build test (or
# any other action that builds the code) and ./Build libfoo when an artifact
# is missing or the names or contents of its sources and headers have
# changed since the last build (see My::LibFoo::fingerprint); otherwise it
# is left alone.

sub ACTION_code
{
  my($self) = @_;
  $self->depends_on('libfoo');
  $self->SUPER::ACTION_code(@_);
}

sub ACTION_libfoo
{
  my($self) = @_;
  return if My::LibFoo->up_to_date($self);
  My::LibFoo->build_libfoo($self);
}

# The XS module includes the headers in foo/ and links libfoostatic, which
# Module::Build does not know.  When the fixture it was built against (by
# fingerprint, which covers the headers and everything in libfoostatic) is
# not the current one, remove the XS object and module, so that
# Module::Build recompiles and relinks them.
sub process_xs
{
  my($self, $file) = @_;
  my $spec = $self->_infer_xs_spec($file);
  my $fingerprint = My::LibFoo->fingerprint;
  my $built = $self->notes('xs_fixture_fingerprint');
  unless(defined $built && $built eq $fingerprint)
  {
    $self->notes(xs_fixture_fingerprint => undef);
    unlink grep { -e } $spec->{obj_file}, $spec->{lib_file};
  }
  # Record how the XS module was built (xs_build, for the benchmark
  # report) only when this build actually made it: a build that finds it up
  # to date must keep the record of the build that did, even if the
  # compiler has changed since.
  require Time::HiRes;
  my $identity = sub { my @st = Time::HiRes::stat($spec->{lib_file}); @st ? join(':', @st[1, 7, 9]) : undef };
  my $before = $identity->();
  $self->SUPER::process_xs($file);
  my $after = $identity->();
  if(!defined $before || !defined $after || $before ne $after)
  {
    my $summary = My::LibFoo->build_summary(%{ $self->cbuilder->{config} || {} });
    $summary->{extra_compiler_flags} = join ' ', @{ $self->extra_compiler_flags };
    $self->notes(xs_build => $summary);
  }
  $self->notes(xs_fixture_fingerprint => $fingerprint);
}

# Not part of the default build: it downloads Affix from CPAN.
# Run "./Build affix" to build the plain and nofast variants into _affix/.
sub ACTION_affix
{
  require My::Affix;
  My::Affix->build_affix;
}

1;
