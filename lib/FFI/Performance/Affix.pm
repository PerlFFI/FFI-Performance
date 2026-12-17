package FFI::Performance::Affix;

use strict;
use warnings;
use FFI::Performance::AffixCommon;
use base qw( Exporter );

# Unmodified Affix release from CPAN (version pinned in inc/My/Affix.pm).
# Signatures that qualify for Affix's specialized XSUBs use them.

our @EXPORT = qw( test1 test2 test3 test4 test5 );

BEGIN {
  FFI::Performance::AffixCommon->load('plain');
  FFI::Performance::AffixCommon->bind(__PACKAGE__);
}

1;
