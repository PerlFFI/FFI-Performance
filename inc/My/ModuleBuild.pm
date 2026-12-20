package My::ModuleBuild;

use strict;
use warnings;
use My::LibFoo;
use base qw( Module::Build );

# The native fixture in foo/ is rebuilt by every ./Build, ./Build test (or
# any other action that builds the code) and ./Build libfoo whose artifacts
# are missing or older than any source or header in foo/; otherwise it is
# left alone.  See My::LibFoo.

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
# Module::Build does not know: when either is newer than the compiled XS
# object or the linked module, remove both, so that Module::Build recompiles
# and relinks them.
sub process_xs
{
  my($self, $file) = @_;
  my $spec = $self->_infer_xs_spec($file);
  my @derived = ($spec->{obj_file}, $spec->{lib_file});
  unless($self->up_to_date([ $file, My::LibFoo->headers, My::LibFoo->static_libs ], \@derived))
  {
    unlink grep { -e } @derived;
  }
  $self->SUPER::process_xs($file);
}

# Not part of the default build: it downloads Affix from CPAN.
# Run "./Build affix" to build the plain and nofast variants into _affix/.
sub ACTION_affix
{
  require My::Affix;
  My::Affix->build_affix;
}

1;
