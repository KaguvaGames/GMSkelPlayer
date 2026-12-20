#!/usr/bin/perl
# register_files.pl <project.yyp> <datafiles folder>: lists every file of the folder as an Included File of the (copied) project.
use strict; use File::Find;
my ($yyp, $dir) = @ARGV; my %have; local $/;
open(my $f, '<', $yyp) or die $yyp; my $s = <$f>; close $f;
$have{"$1/$2"} = 1 while $s =~ /"filePath":\s*"([^"]+)"[^}]*?"name":\s*"([^"]+)"/g;
my @add;
find({ no_chdir => 1, wanted => sub { return unless -f $_; (my $r = $_) =~ s/^\Q$dir\E\///; return if $r =~ /(^|\/)\./;
    my ($p, $n) = ("datafiles/$r") =~ m{^(.*)/([^/]+)$}; return if $have{"$p/$n"};
    push @add, qq({"\$GMIncludedFile":"","%Name":"$n","CopyToMask":-1,"filePath":"$p","name":"$n","resourceType":"GMIncludedFile","resourceVersion":"2.0",},); } }, $dir);
my $t = join("\n    ", @add);
$s =~ s/"IncludedFiles":\s*\[/"IncludedFiles":[\n    $t/ or die "no IncludedFiles";
open($f, '>', $yyp); print $f $s; print scalar(@add) . " files added\n";
