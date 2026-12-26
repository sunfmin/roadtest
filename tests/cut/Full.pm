# Fail one write on the scratch Mac, without filling a real volume.
package Full;
use strict;
use warnings;
use Errno qw(ENOSPC);
use IO::Handle;

my $active = $ENV{ROADTEST_MAC} && $0 eq '-e' &&
  ($ARGV[0] // '') eq ($ENV{FULL_AT} // 'none');
my $failed;
my $sync = \&IO::Handle::sync;
no warnings 'redefine';
*IO::Handle::sync = sub {
  if ($active && $ARGV[0] ne 'net-cut' && !-d $_[0] && !$failed++) {
    $! = ENOSPC;
    return;
  }
  goto &$sync;
};

# This rename comes after the cut, in the detached process.
*CORE::GLOBAL::rename = sub ($$) {
  if ($active && $_[1] =~ m{/net$} && !$failed++) {
    $! = ENOSPC;
    return 0;
  }
  CORE::rename($_[0], $_[1]);
};
1;
