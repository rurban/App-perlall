#!perl
use strict;
use warnings;

use Test::More tests => 5;

{
  my $X = $^X =~ m/\s/ ? qq{"$^X"} : $^X;
  # fake home for cpan-testers
  # no fake requested ## local $ENV{HOME} = tempdir( CLEANUP => 1 );
  my $c = qx{ $X script/perlall -d -v --dryrun build 5.15.4d blead };
  like( $c, qr/^\[debug\]   received command: build$/m, "cmd=build" );
  like( $c, qr/received options: -d -v --dryrun/m, "options" );
  like( $c, qr/received parameters: 5.15.4d blead/m, "params" );
  # if $perl-git/.git exists check more
  like( $c, qr/post-configure archname fixes/m, "almost through" );
  like( $c, qr/5.15.4d\@blead faked$/m, "fake end" );
}
