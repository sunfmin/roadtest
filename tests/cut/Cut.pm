# Cuts a command of roadtest off at one point of its work on a device: a test
# loads it into every Perl program that `roadtest` runs there, by PERL5OPT.
# The points are counted in the file CUT names, over all programs of a
# command: each program begun, each about to rename, delete or run another,
# each ended. At the one numbered CUT_AT the `roadtest` above is killed with
# SIGKILL, and with it the program itself, as when the whole Mac goes down;
# with CUT_ONLY, `roadtest` alone, and what runs on the device goes on. A
# process that left its command for a session of its own has no points: the
# command is no longer above it, and it goes on when that is cut off.
package Cut;
use strict;
use warnings;

my $live = $0 eq '-e' && $ENV{CUT};
my $me = $$;

sub point {
  return if !$live || $$ != $me && getpgrp() == $$;
  open(my $f, '>>', $ENV{CUT}) or return;
  syswrite $f, '.';
  my $n = -s $f;
  close $f;
  return if $n != $ENV{CUT_AT};
  my $pid = $$;
  my @between;
  while ($pid > 1) {
    my ($up, $name) = `/bin/ps -ww -o ppid=,comm= -p $pid` =~ /^\s*(\d+)\s+(.*)$/ or last;
    if ($name =~ /main\.exe$/) { kill KILL => $pid; last }
    push @between, $pid;
    $pid = $up;
  }
  kill KILL => reverse @between if !$ENV{CUT_ONLY};
}

BEGIN {
  *CORE::GLOBAL::rename = sub ($$) { point(); CORE::rename($_[0], $_[1]) };
  *CORE::GLOBAL::unlink = sub (@) { point(); CORE::unlink(@_ ? @_ : $_) };
  *CORE::GLOBAL::fork = sub () { point(); CORE::fork() };
}
sub import { point() }
END { point() if $$ == $me }
1;
