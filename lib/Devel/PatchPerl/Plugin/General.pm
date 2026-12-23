package Devel::PatchPerl::Plugin::General;
use base 'Devel::PatchPerl';
our $VERSION = '0.55';

=head1 NAME

Devel::PatchPerl::Plugin::General - general perl build patches

=head1 DESCRIPTION

Plugin for Devel::PatchPerl for general build patches which should
be provided by Devel::PatchPerl, but are not yet.

=head1 PATCHES

This list is complete:

    5.19.3-5: Compress::Raw::Zlib -g3 final link failed: Memory exhausted
    5.6-5.25.0: RT #128131 Configure symbol detection with -flto
                (backport of adec5bbf0b, a62f0e8c1a). Without it e.g.
                setlocale_r, setproctitle and the set*ent_r functions are
                misdetected, and the build fails.
    5.x:        SDBM_File: no own malloc and free declarations in
                sdbm.c, which conflict with stdlib.h with gcc >= 14
                (C23).

=head2 Devel::PatchPerl::Plugin::General::patchperl($class, {version,source,patchexe})

Apply patches in Devel::PatchPerl::Plugin::General depending on the
perl version. See L<Devel::PatchPerl::Plugin>.

Every patch is recorded in patchlevel.h, visible in myconfig.
If a patch fails the script dies.

=cut

sub patchperl {
  my $class = shift;
  my %args = @_;
  my ($vers, $source, $patch_exe) = @args{qw(version source patchexe)};
  for my $p ( grep { Devel::PatchPerl::_is( $_->{perl}, $vers ) } @Devel::PatchPerl::general_patch ) {
    for my $s (@{$p->{subs}}) {
      my ($sub, @args) = @$s;
      push @args, $vers unless scalar @args;
      $sub->(@args);
    }
  }
}


package
  Devel::PatchPerl;

use File::Copy;

# Not @Devel::PatchPerl::patch: that would clobber the core patch list
# and the lists of the other plugins.
our @general_patch = (
  {
    perl => [ qr/^5\.19\.[345]$/ ],
    subs => [ [ \&_patch_CompressRawZlib] ],
  },
  {
    perl => [ qr/^5\./ ], # content-based, a no-op if already fixed
    subs => [ [ \&_patch_configure_csym_lto ] ],
  },
  {
    perl => [ qr/^5\./ ], # content-based, a no-op if already fixed
    subs => [ [ \&_patch_sdbm_malloc ] ],
  },
);

sub _add_patchlevel_general {
  my $vers = shift;
  my $line = shift;
  my $success;
  File::Copy::cp("patchlevel.h", "patchlevel.h.orig");
  open my $in, "<", "patchlevel.h.orig" or return;
  open my $out, ">", "patchlevel.h" or return;
  $line =~ s/"/\\"/g;
  # right after the first NULL in local_patches[], as patchlevel.h does
  my $qr = qr/^\tNULL$/;
  while (my $s = <$in>) {
    print $out $s;
    if ($s =~ $qr) {
      $success++;
      print $out "\t,\"".$line."\"\n";
    }
  }
  close $in;
  close $out;
  print STDERR "patched: $line\n";
  return $success;
}

sub _patch_CompressRawZlib
{
#From 82876fa94f7e69a7dc706d083a03f26b43d0cb4c Mon Sep 17 00:00:00 2001
#From: Reini Urban <rurban@x-ray.at>
#Date: Wed, 23 Oct 2013 10:38:28 -0500
#Subject: [PATCH] [CPAN #88936] Compress-Raw-Zlib -g3: final link failed:
# Memory exhausted
#
#---
# cpan/Compress-Raw-Zlib/Makefile.PL | 8 +++++++-
# 1 file changed, 7 insertions(+), 1 deletion(-)
  _patch(<<'END');
diff cpan/Compress-Raw-Zlib/Makefile.PL~ cpan/Compress-Raw-Zlib/Makefile.PL
index d8c060d..aba7abc 100644
--- cpan/Compress-Raw-Zlib/Makefile.PL~
+++ cpan/Compress-Raw-Zlib/Makefile.PL
@@ -6,6 +6,7 @@ require 5.006 ;
 use private::MakeUtil;
 use ExtUtils::MakeMaker 5.16 ;
 use ExtUtils::Install (); # only needed to check for version
+use Config;
 
 my $ZLIB_LIB ;
 my $ZLIB_INCLUDE ;
@@ -14,6 +15,10 @@ my $OLD_ZLIB = '' ;
 my $WALL = '' ;
 my $GZIP_OS_CODE = -1 ;
 my $USE_PPPORT_H = ($ENV{PERL_CORE}) ? '' : '-DUSE_PPPORT_H';
+my $OPTIMIZE = $Config{'optimize'};
+if ($Config{'gccversion'} and $OPTIMIZE =~ /-g3/) {
+  $OPTIMIZE =~ s/-g3/-g/; # [88936] out of memory with -g3 since 2.062
+}
 
 #$WALL = ' -pedantic ' if $Config{'cc'} =~ /gcc/ ;
 #$WALL = ' -Wall -Wno-comment ' if $Config{'cc'} =~ /gcc/ ;
@@ -81,7 +86,8 @@ WriteMakefile(
         ? zlib_files($ZLIB_LIB)
         : (LIBS => [ "-L$ZLIB_LIB -lz " ])
     ),
-      
+    OPTIMIZE => $OPTIMIZE,
+
     INSTALLDIRS => ($] >= 5.009 && $] < 5.011 ? 'perl' : 'site'),
 
     META_MERGE => {
-- 
1.8.4.rc3

END

  _add_patchlevel_general(@_, "CPAN #88936 Compress-Raw-Zlib -g3: final link failed: Memory exhausted");
}

# The csym probe in Configure checks for a symbol with
#   int main() { if(p() && p() != (void *)main) ... }   (5.19.10-5.25.0)
#   int main() { if(p()) ... }                            (older)
# With -O2 -flto the compiler folds the condition to true, drops the only
# reference to the symbol, and every symbol is "found".
sub _patch_configure_csym_lto
{
  my $vers = shift;
  open my $in, "<", "Configure" or die "Configure: $!\n";
  my $src = do { local $/; <$in> };
  close $in;
  my $n = $src =~ s/int main\(\) \{ if\(p\(\)(?: && p\(\) != \(void \*\)main)?\) return\(0\); else return\(1\); \}/int main(int argc, char **argv) { if(p() && p() != (void *)argv[0]) return(0); else return(1); }/g;
  return unless $n;
  my $mode = (stat "Configure")[2];
  chmod $mode | 0200, "Configure";
  open my $out, ">", "Configure" or die "Configure: $!\n";
  print $out $src;
  close $out;
  chmod $mode, "Configure";
  print STDERR "patched Configure: csym -flto symbol detection\n";
  _add_patchlevel_general($vers, "RT #128131 fix Configure symbol detection with -flto");
}

# sdbm.c declares malloc and free itself, as char *malloc(size_t) and
# int free(char *) with the old Malloc_t and Free_t, which conflicts with
# stdlib.h: an error with gcc >= 14.
sub _patch_sdbm_malloc
{
  my $vers = shift;
  my $file = -f "ext/SDBM_File/sdbm.c" ? "ext/SDBM_File/sdbm.c"
           : -f "ext/SDBM_File/sdbm/sdbm.c" ? "ext/SDBM_File/sdbm/sdbm.c" : return;
  open my $in, "<", $file or die "$file: $!\n";
  my $src = do { local $/; <$in> };
  close $in;
  my $n = $src =~ s/^extern Malloc_t malloc\(MEM_SIZE\);\n^extern Free_t free\(Malloc_t\);\n//m;
  return unless $n;
  my $mode = (stat $file)[2];
  chmod $mode | 0200, $file;
  open my $out, ">", $file or die "$file: $!\n";
  print $out $src;
  close $out;
  chmod $mode, $file;
  print STDERR "patched $file: no own malloc and free declarations\n";
  _add_patchlevel_general($vers, "SDBM_File: no own malloc and free declarations");
}

1;
