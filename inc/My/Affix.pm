package My::Affix;

use strict;
use warnings;
use autodie qw( system );
use Cwd qw( abs_path );
use Digest::SHA;
use File::Path qw( make_path remove_tree );
use File::Spec;
use File::Temp ();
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
  $class->cached_tarball($tarball);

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

# Make sure $tarball is the pinned release, downloading it if needed, and
# return its path.  A cached copy is used only if its checksum matches.
# Otherwise the release is downloaded to a fresh temporary file in the same
# directory, verified, and only then renamed over the cache, so a corrupt or
# partial download is never promoted.  A fresh file also means HTTP::Tiny
# makes an unconditional request: mirroring onto the stale cache could get a
# 304 Not Modified and keep the corrupt file.
#
# $fetch is for tests: it is called as $fetch->($url, $tempfile) and must
# die on failure.  It defaults to an HTTP::Tiny download.
sub cached_tarball
{
  my($class, $tarball, $fetch) = @_;
  $fetch ||= \&http_fetch;

  return $tarball if -f $tarball && sha256($tarball) eq $SHA256;

  my($vol, $dir) = File::Spec->splitpath($tarball);
  my $tmp = File::Temp->new(
    DIR      => File::Spec->catpath($vol, $dir, ''),
    TEMPLATE => 'download-XXXXXX',
    SUFFIX   => '.tmp',
  );
  close $tmp;

  print "fetching $URL\n";
  $fetch->($URL, $tmp->filename);

  my $got = sha256($tmp->filename);
  die "checksum mismatch for $URL: got $got expected $SHA256\n" unless $got eq $SHA256;

  rename $tmp->filename, $tarball or die "unable to rename @{[ $tmp->filename ]} to $tarball: $!";
  $tmp->unlink_on_destroy(0);
  $tarball;
}

sub http_fetch
{
  my($url, $dest) = @_;
  my $res = HTTP::Tiny->new->get($url);
  die "unable to fetch $url: $res->{status} $res->{reason}\n" unless $res->{success};
  open my $fh, '>:raw', $dest or die "unable to write $dest: $!";
  print {$fh} $res->{content} or die "unable to write $dest: $!";
  close $fh or die "unable to write $dest: $!";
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
