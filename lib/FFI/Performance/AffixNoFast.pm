package FFI::Performance::AffixNoFast;

use strict;
use warnings;
use FFI::Performance::AffixCommon;
use base qw( Exporter );

# Same Affix release, patched (affix/Affix-v1.4.4-no-fast-xsub.patch) so that
# every binding goes through the general-purpose infix dispatch path.

our @EXPORT = ( @FFI::Performance::AffixCommon::FUNCTIONS, @FFI::Performance::AffixCommon::HELPERS );

# test4 writes back through its pointers: the benchmark treats losing this
# as a failure (see case 06 in FFI::Performance::Cases).
our $WRITEBACK = 1;

# array arguments are written back: losing this is a failure (cases 52-54)
our $ARRAY_WRITEBACK = 1;

# which dispatch path each binding uses, for the benchmark report
sub dispatch { FFI::Performance::AffixCommon->dispatch }

BEGIN {
  FFI::Performance::AffixCommon->load('nofast');
  FFI::Performance::AffixCommon->bind(__PACKAGE__);
  FFI::Performance::AffixCommon->install_helpers(__PACKAGE__);

  my @fast = grep { $FFI::Performance::AffixCommon::DISPATCH{$_} eq 'fast' }
             sort keys %FFI::Performance::AffixCommon::DISPATCH;
  die "patched Affix still selected a specialized XSUB for: @fast" if @fast;
}

1;

__END__

=encoding utf8

=head1 NAME

FFI::Performance::AffixNoFast - Affix with its specialized XSUBs disabled

=head1 SYNOPSIS

 ./Build affix
 perl -Mblib -MFFI::Performance::AffixNoFast -E 'say test1(22)'

=head1 DESCRIPTION

This module binds the benchmark functions in F<foo/libfoo> with a copy of
L<Affix> that is patched so that every call goes through Affix's
general-purpose dispatch path.  It sits next to
L<FFI::Performance::Affix>, which uses the same Affix release unmodified.

=head1 RATIONALE

Affix has two ways to call a native function.

=over 4

=item Specialized XSUBs

A fixed set of signatures with one to three plain scalar arguments gets a
hand-written XSUB that casts the target to a typed C function pointer and
calls it directly.  In v1.4.4 the set is:

=over 4

=item *

one, two or three arguments, all C<double>, C<float>, C<int32_t> or
C<uint32_t>, returning the same type;

=item *

C<(double, int32_t)> or C<(int32_t, double)>, returning C<double>;

=item *

one, two or three arguments, all C<double>, C<int32_t> or C<uint32_t>,
returning C<void>.

=back

The list is in C<_select_fast_xsub()> in Affix's F<lib/Affix.c>.  A
specialized XSUB skips the generic dispatch loop, the argument buffer
allocations, the infix trampoline and the return-type switch.

=item General-purpose dispatch

Everything else: pointers, strings, arrays, structs, callbacks, enums,
output parameters, variadic functions, and scalar signatures with more than
three arguments or mixed types that have no specialized XSUB.  These go
through Affix's marshalling plan and an infix trampoline.

=back

The specialized XSUBs are a real and worthwhile optimization, but they
behave like a small hand-written XS binding, not like an FFI.  Benchmarks
built mostly from simple signatures, such as Affix's own published ones,
therefore measure the specialized XSUBs rather than Affix's FFI.  For
anything more complex than those signatures, the general-purpose path is
what you get.

Patching out the selection lets the benchmark answer two separate questions:

=over 4

=item *

How fast is Affix's general-purpose FFI dispatch, compared with
L<FFI::Platypus> and the other implementations, on the same signatures?

=item *

How much of Affix's speed on simple signatures comes from the specialized
XSUBs?  This is the difference between L<FFI::Performance::Affix> and this
module on a signature that qualifies.

=back

The second question also matters for Platypus, which may grow similar
specialized XSUBs (L<https://github.com/PerlFFI/FFI-Platypus/issues/421>).
The first one is a precondition for judging whether infix would be a useful
backend for Platypus.  See
L<https://github.com/PerlFFI/FFI-Platypus/issues/423>.

=head1 THE PATCH

F<affix/Affix-v1.4.4-no-fast-xsub.patch> removes the one C<if> in
F<lib/Affix.c> that calls C<_select_fast_xsub()> when a binding is created.
C<affix-E<gt>fast_xsub> therefore stays C<NULL>, and Affix installs its
generic trigger, exactly as it already does for every signature that does
not qualify.  Nothing else changes: the specialized XSUBs are still compiled
in, and the marshalling, the trampolines and the generic dispatch code are
the same as upstream.  This keeps the general-purpose path being measured
identical to the one in the release.

The patch is applied to a pinned release (v1.4.4, verified by SHA-256 in
F<inc/My/Affix.pm>), not to a moving target.  Moving to a new Affix release
means updating the pin and checking that the patch still applies and still
removes only the selection.

=head1 VERIFICATION

It is not enough to trust that the patch applied.  When it binds each
function, L<FFI::Performance::AffixCommon> reads the new XSUB's
C<CvXSUBANY> slot.  A specialized XSUB stores the native function's address
there, and the generic path stores its C<Affix> struct.  Comparing the slot
with the symbol's address (from L<FFI::Platypus>) tells which path the
binding uses.

This module dies at load time if any binding still uses a specialized XSUB,
so a benchmark run can never silently time the fast path under this name.
F<t/impl_affix_nofast.t> checks that every binding is generic, and
F<t/impl_affix.t> checks that the unpatched release does use a specialized
XSUB for C<test1>.

=head1 WHICH CASES ARE AFFECTED

Of the benchmark cases in L<FFI::Performance::Cases>, these use a
specialized XSUB in the unpatched release, so they are the cases where this
module and L<FFI::Performance::Affix> use different call paths:

=over 4

=item 01 single integer argument and return (C<int>)

=item 13 signed 32-bit integer argument and return

=item 14 unsigned 32-bit integer argument and return

=item 17 float argument and return

=item 18 double argument and return

=item 19 two double arguments

=back

F<t/impl_affix.t> checks that the unpatched release uses a specialized XSUB
for exactly these.  For the other cases, both variants use the same
general-purpose dispatch implementation, and no systematic performance
difference is expected.  They are still separate builds, though, so compiler
optimization, code layout or alignment can produce small differences between
them even there.

=head1 CAVEATS

=over 4

=item *

Both this module and L<FFI::Performance::Affix> load a package called
C<Affix>, from different builds under F<_affix/>.  They cannot be loaded in
the same process; F<bin/ffi-performance-benchmark> runs each implementation
in its own fresh Perl process (L<FFI::Performance::Worker>) for this
reason, and each variant checks that the only Affix XS library loaded is
its own.

=item *

The patched Affix is a measuring tool, not a supported configuration.  Its
results describe Affix's general-purpose path, not what an Affix user gets
for a signature that qualifies for a specialized XSUB.

=back

=head1 SEE ALSO

=over 4

=item L<FFI::Performance::Affix>

=item L<Affix>

=item L<FFI::Platypus>

=back

=head1 AUTHOR

Graham Ollis E<lt>plicease@cpan.orgE<gt>

=head1 COPYRIGHT AND LICENSE

This software is copyright (c) 2026 by Graham Ollis

This is free software; you can redistribute it and/or modify it under
the same terms as the Perl 5 programming language system itself.

=cut
