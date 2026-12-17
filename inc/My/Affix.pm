package My::Affix;

use strict;
use warnings;
use autodie qw( system );
use Cwd qw( abs_path );
use Digest::SHA;
use File::Path qw( make_path remove_tree );
use File::Spec;
use File::chdir;
use HTTP::Tiny;

# Build two copies of Affix from the same pinned CPAN release:
#
#   _affix/plain   unmodified upstream release
#   _affix/nofast  same release with specialized XSUB selection disabled
#                  (affix/Affix-v1.4.4-no-fast-xsub.patch)
#
# They are installed side by side rather than into site_perl because both
# provide the package Affix, so only one can be loaded per process.  The
# benchmark runs each implementation in its own process.

our $VERSION = 'v1.4.4';
our $URL     = "https://cpan.metacpan.org/authors/id/S/SA/SANKO/Affix-$VERSION.tar.gz";
our $SHA256  = '4e8ab1cd87a10546f12b73405a06bcfaa563ebd5521433a200ea1aeb13b40418';
our $PATCH   = "affix/Affix-$VERSION-no-fast-xsub.patch";

my %variants = (
  plain  => [],
  nofast => [ $PATCH ],
);

sub build_affix
{
  my($class) = @_;

  my $root    = abs_path('.');
  my $top     = File::Spec->catdir($root, '_affix');
  my $tarball = File::Spec->catfile($top, "Affix-$VERSION.tar.gz");

  make_path($top);
  fetch($tarball) unless -f $tarball && sha256($tarball) eq $SHA256;
  my $got = sha256($tarball);
  die "checksum mismatch for $tarball: got $got expected $SHA256" unless $got eq $SHA256;

  foreach my $variant (sort keys %variants)
  {
    my $src     = File::Spec->catdir($top, 'src', $variant);
    my $install = File::Spec->catdir($top, $variant);
    remove_tree($src, $install);
    make_path($src);

    {
      local $CWD = $src;
      run('tar', 'xzf', $tarball);
    }

    local $CWD = File::Spec->catdir($src, "Affix-$VERSION");
    run('patch', '-p1', '-i', File::Spec->catfile($root, $_)) for @{ $variants{$variant} };
    run($^X, 'Build.PL', "--install_base=$install");
    # Affix::Builder writes a broken shebang into Build, so run it via $^X.
    run($^X, 'Build');
    run($^X, 'Build', 'install');
  }
}

sub fetch
{
  my($dest) = @_;
  print "fetching $URL\n";
  my $res = HTTP::Tiny->new->mirror($URL, $dest);
  die "unable to fetch $URL: $res->{status} $res->{reason}" unless $res->{success};
}

sub sha256
{
  Digest::SHA->new(256)->addfile($_[0])->hexdigest;
}

sub run
{
  my(@cmd) = @_;
  print "@cmd\n";
  system @cmd;
}

1;
