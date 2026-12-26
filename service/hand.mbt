///|
/// A measurement only needs the process runner and the checks on the
/// app's path, bundle identifier and signing team.
let hand_start : String =
  #|use strict; use warnings;
  #|use File::Basename; use JSON::PP; use POSIX (); use IO::Select;
  #|$| = 1; $SIG{PIPE} = 'IGNORE';
  #|my $home = $ENV{HOME};
  #|$ENV{PATH} = join ':', $ENV{PATH} // '', '/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin', "$home/homebrew/bin", "$home/.local/bin";
  #|my $json = JSON::PP->new->utf8->canonical->allow_nonref;
  #|my ($verb, @args) = @ARGV;
  #|
  #|# What a program says: its exit code, stdout, stderr. A reference first is its stdin.
  #|sub said {
  #|  my $in = ref $_[0] ? ${ shift() } : ''; my @cmd = @_;
  #|  # A device with a full disk must still be able to turn its network on.
  #|  pipe(my $r, my $w) && pipe(my $ir, my $iw) && pipe(my $er, my $ew) or die "no pipe: $!\n";
  #|  my $pid = fork; defined $pid or die "no process: $!\n";
  #|  if (!$pid) {
  #|    open(STDIN, '<&', $ir) && open(STDOUT, '>&', $w) && open(STDERR, '>&', $ew) or POSIX::_exit(127);
  #|    close $_ for $r, $w, $ir, $iw, $er, $ew;
  #|    { no warnings; exec { $cmd[0] } @cmd; } POSIX::_exit(127);
  #|  }
  #|  close $w; close $ew; close $ir; print $iw $in; close $iw;
  #|  my ($out, $said) = ('', ''); my $pipes = IO::Select->new($r, $er);
  #|  while ($pipes->count) {
  #|    for my $f ($pipes->can_read) {
  #|      my $n = sysread $f, my $part, 65536; defined $n or die "cannot read a pipe: $!\n";
  #|      if (!$n) { $pipes->remove($f); close $f }
  #|      elsif ($f == $r) { $out .= $part } else { $said .= $part }
  #|    }
  #|  }
  #|  waitpid($pid, 0) == $pid or die "cannot wait for a process: $!\n";
  #|  my $code = $? & 127 ? 128 + ($? & 127) : $? >> 8;
  #|  return ($code, $out, $said);
  #|}
  #|# The same, where any end but a good one ends this program too.
  #|sub must {
  #|  my ($code, $out, $err) = said(@_); return $out unless $code;
  #|  my @cmd = grep { !ref } @_;
  #|  my ($why) = reverse grep { /\S/ } split /\n/, "$out\n$err";
  #|  die "`$cmd[0]` is not there\n" if $code == 127;
  #|  die "`$cmd[0]` exited $code: " . ($why // 'it said nothing') . "\n";
  #|}
  #|sub at { my $p = shift; $p =~ s{^~/}{$home/}; $p }
  #|sub there { my @s = lstat $_[0]; @s || $!{ENOENT} or die "$_[0]: $!\n"; scalar @s }
  #|# Check every component, including ones made since the change began.
  #|sub directory {
  #|  my $path = shift; my $base = index($path, "$home/") == 0 ? $home : '';
  #|  $base ne '' || $path =~ m{^(/System)?/Applications/} or die "unexpected directory `$path`\n";
  #|  for my $part (split '/', substr($path, length($base) + 1), -1) {
  #|    length($part) && $part ne '.' && $part ne '..' or die "unexpected directory `$path`\n";
  #|    $base .= "/$part"; next unless there($base);
  #|    -d _ or die "`$base` is a link or is not a directory\n";
  #|  }
  #|  $path
  #|}
  #|# A path alone cannot identify what can be closed, moved or opened.
  #|sub target {
  #|  my ($path, $bundle, $team) = @_; my $app = directory(at($path));
  #|  return $app unless there($app);
  #|  my $plist = directory("$app/Contents") . '/Info.plist';
  #|  there($plist) && -f _ or die "`$app` has no Info.plist of its own\n";
  #|  my $id = must('plutil', '-extract', 'CFBundleIdentifier', 'raw', '-o', '-', $plist); chomp $id;
  #|  $id eq $bundle or die "`$app` is not the project's app `$bundle`\n";
  #|  if (length $team) {
  #|    must('codesign', '--verify', '--deep', '--strict', $app);
  #|    my ($code, undef, $sign) = said('codesign', '-dv', $app);
  #|    !$code && $sign =~ /^TeamIdentifier=\Q$team\E$/m or die "`$app` is not signed by `$team`\n";
  #|  }
  #|  $app
  #|}
  #|sub installed { my $app = target(@_); there($app) or die "`$app` is not installed\n"; $app }

///|
/// Each stored way back includes this program so it needs nothing installed
/// on the device. One change at a time under ~/.local/share/roadtest, with
/// a verified copy in kept/<id>, a move marked in aside/<id> and an
/// ended/<id> marker to stop a late command from making the change again.
/// A failure is its last line on stderr.
let hand : String =
  #|use Digest::SHA; use Fcntl qw(:flock :DEFAULT); use File::Find;
  #|use File::Path qw(make_path remove_tree); use IO::Handle;
  #|my $root = "$home/.local/share/roadtest";
  #|my ($id, $kept, $mark, $ended, $lock, $secret);
  #|sub admin { must(\"$secret\n", 'sudo', '-k', '-S', '-p', '', '--', @_) }
  #|sub held {
  #|  my $path = shift; sysopen(my $f, $path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK) or die "$path: $!\n";
  #|  -f $f or die "$path: not a regular file\n";
  #|  my $text = '';
  #|  while (1) { my $n = sysread $f, my $part, 65536; defined $n or die "$path: $!\n"; last unless $n; $text .= $part }
  #|  close $f or die "$path: $!\n"; $text
  #|}
  #|sub sync_parent {
  #|  my $dir = dirname(shift); sysopen(my $f, $dir, O_RDONLY | O_NOFOLLOW) or die "$dir: $!\n";
  #|  $f->sync && close $f or die "$dir: $!\n";
  #|}
  #|sub saved { my ($f, $path) = @_; $f->flush && $f->sync && close $f or die "$path: $!\n" }
  #|# Written whole or not at all, and on the disk before anything goes on.
  #|sub hold {
  #|  my ($to, $text) = @_;
  #|  !there("$to.new") || unlink("$to.new") or die "$to.new: $!\n";
  #|  sysopen(my $f, "$to.new", O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0600) or die "$to: $!\n";
  #|  print $f $text or die "$to: $!\n"; saved($f, $to);
  #|  rename "$to.new", $to or die "$to: $!\n"; sync_parent($to);
  #|}
  #|sub until_so { my ($seconds, $so) = @_; my $end = time + $seconds;
  #|  while (1) { return 1 if $so->(); return 0 if time >= $end; select undef, undef, undef, 0.1 } }
  #|
  #|# Read flags, ACLs and extended attributes in batches. Neither command
  #|# follows symlinks. Numeric ACLs and escaped names keep each row distinct.
  #|sub metadata {
  #|  my ($all, $top, $package, @files) = @_;
  #|  local $ENV{LC_ALL} = 'C'; local $ENV{CLICOLOR_FORCE}; delete $ENV{CLICOLOR_FORCE};
  #|  my ($bad, $rows, $why) = said('/bin/ls', '-ldenOb', @files);
  #|  !$bad && !length($why) or die "cannot read flags and ACLs in `$top`\n";
  #|  my $count = 0;
  #|  for (split /\n/, $rows) {
  #|    if (/^\S+\s+\d+\s+\d+\s+\d+\s+(\S+)/) { $all->add("flags\0$1\0"); $count++ }
  #|    elsif (/^\s*\d+:/) { $all->add("acl\0$_\0") }
  #|    else { die "unexpected flags or ACL in `$top`\n" }
  #|  }
  #|  $count == @files or die "not all flags and ACLs could be read in `$top`\n";
  #|  my ($code, $attrs, $err) = said('/usr/bin/xattr', '-vslx', @files);
  #|  !$code && !length($err) or die "cannot read extended attributes in `$top`\n";
  #|  $attrs =~ s/^\Q$top\E//mg;
  #|  # Only a package in transit acquires a different Mac's provenance and owner.
  #|  $attrs =~ s/^.*: com\.apple\.provenance:\n(?:[0-9a-fA-F]{8}.*\n)*//mg if $package;
  #|  $all->add("attributes\0$attrs\0");
  #|}
  #|# One checksum of a directory whole. '' when there is none. For hard
  #|# links compare the first relative name and the count, not inode numbers.
  #|sub sum {
  #|  my ($top, $package) = @_; return '' unless there($top);
  #|  -d _ or die "`$top` is not a directory\n";
  #|  my $volume = (lstat _)[0]; my (%first, @files);
  #|  my $all = Digest::SHA->new(256); local $SIG{__WARN__} = sub { die @_ };
  #|  find({ no_chdir => 1, preprocess => sub { sort @_ }, wanted => sub {
  #|    my $n = $File::Find::name; my $relative = substr($n, length $top);
  #|    my @s = lstat $n or die "$n: $!\n";
  #|    $s[0] == $volume && (-l _ || -d _ || -f _) or die "`$n` cannot be copied whole\n";
  #|    my $link = '';
  #|    if (-f _ && $s[3] > 1) { $first{$s[1]} //= $relative; $link = "$s[3]:$first{$s[1]}" }
  #|    my $what = -l _ ? readlink $n : -f _ ? Digest::SHA->new(256)->addfile($n, 'b')->hexdigest : '';
  #|    $all->add(join("\0", $relative, $s[2], $package ? '' : "$s[4]:$s[5]", $link, $what) . "\0");
  #|    push @files, $n;
  #|    if (@files == 64) { metadata($all, $top, $package, @files); @files = () }
  #|  } }, $top);
  #|  metadata($all, $top, $package, @files) if @files;
  #|  $all->hexdigest;
  #|}
  #|# Only an atomic rename keeps an original intact, including open files.
  #|sub moved { my ($from, $to) = @_;
  #|  there($to) and die "`$to` is already there\n";
  #|  rename $from, $to or die "`$from` cannot be moved: $!" . asks() . "\n";
  #|  sync_parent($to); sync_parent($from) if dirname($from) ne dirname($to) }
  #|sub asks { $!{EPERM} || $!{EACCES} ? '; ask its person to allow the program that runs roadtest there App Management and Full Disk Access (System Settings, Privacy & Security), or to do it as an administrator' : '' }
  #|sub copied { my ($from, $to, $expected) = @_; my $package = !defined $expected;
  #|  $expected //= sum($from, 1);
  #|  my ($code) = said('ditto', '--clone', $from, $to); must('ditto', $from, $to) if $code;
  #|  $expected ne '' && $expected eq sum($to, $package) or die "the copy of `$from` is not the same as it\n"; }
  #|sub gone { my $p = shift; return unless there($p); remove_tree($p, { error => \my $e });
  #|  if (there($p)) { my ($why) = map { values %$_ } @{ $e || [] }; die "`$p` cannot be deleted: " . ($why // $!) . "\n" } }
  #|
  #|# The app's processes, by the file each runs.
  #|sub pids {
  #|  my $app = at(shift); my @in = ("$app/Contents/");
  #|  my $real = Cwd::realpath($app); push @in, "$real/Contents/" if defined $real;
  #|  my @pids; for (split /\n/, must('ps', '-axww', '-o', 'pid=,comm=')) {
  #|    my ($pid, $file) = /^\s*(\d+)\s(.*)$/ or next;
  #|    push @pids, $pid if grep { index($file, $_) == 0 } @in;
  #|  } @pids;
  #|}
  #|use Cwd ();
  #|sub quit { my $app = shift;
  #|  my @p = pids($app); return unless @p;
  #|  there($app) or die "the running app is no longer there\n";
  #|  kill TERM => @p;
  #|  until_so(10, sub { !pids($app) }) or die "the app is still running: close it there by hand\n"; }
  #|sub closed { pids($_[0]) and die "the app opened again: close it there by hand\n" }
  #|
  #|# Even a domain named for the app can be backed by a link.
  #|sub own_plist {
  #|  my $file = directory("$home/Library/Preferences") . "/$_[0].plist";
  #|  return unless there($file);
  #|  -f _ && (lstat _)[3] == 1 or die "`$file` is linked or not a regular file\n";
  #|}
  #|sub defaults { own_plist($_[1]); must('defaults', @_) }
  #|# A defaults domain as its plist, '' for one that holds nothing.
  #|sub domain { my $out = defaults('export', $_[0], '-'); $out =~ m{<dict/>\s*</plist>} ? '' : $out }
  #|sub digest { length($_[0]) ? Digest::SHA::sha256_hex($_[0]) : '' }
  #|sub home_key {
  #|  my @s = stat $home or die "cannot identify the home directory\n";
  #|  substr(digest(join "\0", $home, $s[1], $<), 0, 16)
  #|}
  #|my $change = qr/roadtest-\d+-[0-9a-f]{32}-([0-9a-f]{16})(?:-quit)?/;
  #|my $earlier = qr/roadtest-\d+(?:-[0-9a-f]{32})?/;
  #|sub movable {
  #|  my $at = at(shift);
  #|  $at =~ m{^\Q$home\E/Library/Containers/[^/]+(?:/Data)?$}i and die "macOS manages `$at`; name the app's own directories under Data instead\n";
  #|  directory($at)
  #|}
  #|# The store names the paths even if the device loses its records. Only
  #|# checksums travel back to the host, never the preferences themselves.
  #|sub plan {
  #|  my $want = $json->decode($_[0]);
  #|  utf8::encode($_) for @{ $want->{app} }, @{ $want->{paths} };
  #|  $_ = movable($_) for @{ $want->{paths} };
  #|  own_plist($_) for @{ $want->{domains} };
  #|  $want->{away} = directory(at($want->{away})) if length $want->{away};
  #|  $want->{key} = digest(join "\0", $home, (stat $home)[1], $_[0]);
  #|  $want
  #|}
  #|sub snapshot {
  #|  my $want = shift;
  #|  $json->encode({ key => $want->{key}, data => length($want->{away}) ? $want->{app}[1] : '',
  #|    paths => [map { sum(directory($_)) } @{ $want->{paths} }],
  #|    domains => [map { digest(domain($_)) } @{ $want->{domains} }] })
  #|}
  #|sub verify {
  #|  my ($want, $before) = @_;
  #|  snapshot($want) eq $before or die "the app or its data changed since it was read\n";
  #|}
  #|sub placed {
  #|  return "aside\n" if there($mark) || there("$kept/manifest");
  #|  snapshot(plan($_[0]))
  #|}
  #|sub changes_in {
  #|  my $dir = directory(shift); return () unless there($dir);
  #|  opendir(my $d, $dir) or die "$dir: $!\n";
  #|  local $! = 0; my @ids = grep { /^(?:$change|$earlier)\z/ } readdir $d;
  #|  !$! or die "$dir: $!\n";
  #|  closedir $d or die "$dir: $!\n"; @ids
  #|}
  #|# A second store may know nothing of this walk. Check under the
  #|# device lock, including moves whose marker was lost or not yet made.
  #|sub asides {
  #|  my $bundle = shift; my %active;
  #|  for (changes_in("$root/aside")) { $active{$_} = 1 if held("$root/aside/$_") eq $bundle }
  #|  for (changes_in("$root/kept")) {
  #|    my $record = directory("$root/kept/$_") . '/manifest';
  #|    $active{$_} = 1 if there($record) && ($json->decode(held($record))->{data} // '') eq $bundle;
  #|  }
  #|  keys %active
  #|}
  #|sub data_state {
  #|  my ($bundle, $before) = @_; my @active = asides($bundle);
  #|  return '' if !@active && !defined $before;
  #|  return '' if @active == 1 && $active[0] eq $id && defined $before && held("$kept/manifest") eq $before;
  #|  die "this store and the device disagree about the data of `$bundle`\n";
  #|}
  #|
  #|# Moves every path and domain away, a verified copy of each made before anything is touched.
  #|sub aside {
  #|  my ($text, $before) = @_; my $want = plan($text); my $was = $json->decode($before);
  #|  data_state($want->{app}[1]) if length $want->{away};
  #|  my $app = target(@{ $want->{app} }); closed($app);
  #|  make_path("$kept/copy", "$kept/original", dirname($mark), { mode => 0700 });
  #|  my $i = 0;
  #|  for my $at (@{ $want->{paths} }) {
  #|    copied($at, "$kept/copy/$i", $was->{paths}[$i]) if there($at);
  #|    $i++;
  #|  }
  #|  for (@{ $want->{domains} }) {
  #|    my $value = domain($_); hold("$kept/copy/$_.plist", $value);
  #|    held("$kept/copy/$_.plist") eq $value or die "the defaults `$_` were not copied whole\n";
  #|  }
  #|  verify($want, $before); closed(target(@{ $want->{app} }));
  #|  hold("$kept/manifest", $before);
  #|  hold($mark, length($want->{away}) ? $want->{app}[1] : '');
  #|  for my $n (0 .. $#{ $want->{paths} }) {
  #|    my $at = directory($want->{paths}[$n]); next unless there($at);
  #|    moved($at, "$kept/original/$n");
  #|    sum("$kept/original/$n") eq $was->{paths}[$n] or die "`$at` changed while being moved\n";
  #|  }
  #|  closed($app);
  #|  for my $name (@{ $want->{domains} }) {
  #|    my $copy = held("$kept/copy/$name.plist");
  #|    domain($name) eq $copy or die "the defaults `$name` changed\n"; next if $copy eq '';
  #|    hold("$kept/moved.$name", ''); defaults('delete', $name);
  #|    domain($name) eq '' or die "the defaults `$name` are still there\n";
  #|  }
  #|  closed($app);
  #|  for (@{ $want->{paths} }) { there($_) and die "`$_` appeared again\n" }
  #|}
  #|# Puts back what `aside` moved, each verified; what is there meanwhile goes to its own place, never mixed in.
  #|sub back {
  #|  my $want = plan(shift);
  #|  there("$kept/manifest") or die "no record of what was moved in `$kept`; check the home and the copies there\n";
  #|  my $before = held("$kept/manifest"); my $was = $json->decode($before);
  #|  $was->{key} eq $want->{key} or die "`$kept` belongs to another home or change\n";
  #|  my $walk = $want->{away}; my $app = target(@{ $want->{app} });
  #|  # Check all the originals before disturbing even one newer file.
  #|  for my $n (0 .. $#{ $want->{paths} }) {
  #|    my $at = $want->{paths}[$n]; my $orig = directory("$kept/original/$n");
  #|    my $old = $was->{paths}[$n];
  #|    if (there($orig)) { sum($orig) eq $old or die "`$orig` has changed; its earlier copy is in `$kept/copy`\n" }
  #|    elsif ($old ne '') { sum($at) eq $old or die "the original of `$at` is missing from `$kept`\n"; next }
  #|    if (!$walk && there($at)) {
  #|      $want->{replacement} && sum($at) eq held("$kept/installed") or die "`$at` has changed; set it aside by hand before restoring\n";
  #|    }
  #|  }
  #|  for my $n (0 .. $#{ $want->{domains} }) {
  #|    my $name = $want->{domains}[$n];
  #|    digest(held("$kept/copy/$name.plist")) eq $was->{domains}[$n] or die "the copy of the defaults `$name` has changed\n";
  #|  }
  #|  $want->{manual} ? closed($app) : quit($app);
  #|  my $away; my $beside = sub { my $name = shift;
  #|    if (!$away) { my $n = 1; $n++ while there("$walk/$id-$n"); $away = directory("$walk/$id-$n"); make_path($away, { mode => 0700 }) }
  #|    "$away/$name" };
  #|  for my $n (0 .. $#{ $want->{paths} }) {
  #|    my $at = directory($want->{paths}[$n]); my $orig = directory("$kept/original/$n");
  #|    next if !there($orig) && $was->{paths}[$n] ne ''; # Already back, or never moved.
  #|    if (there($at)) {
  #|      if ($walk) { moved($at, $beside->("$n-" . basename($at))) }
  #|      else {
  #|        $want->{replacement} && sum($at) eq held("$kept/installed") or die "`$at` changed before it could be put back\n";
  #|        moved($at, "$kept/replacement");
  #|      }
  #|    }
  #|    if (there($orig)) { make_path(dirname($at)); moved($orig, $at) }
  #|  }
  #|  closed($app);
  #|  for my $n (0 .. $#{ $want->{domains} }) {
  #|    my $name = $want->{domains}[$n]; my $old = $was->{domains}[$n]; my $now = domain($name);
  #|    next if digest($now) eq $old;
  #|    $old eq '' || there("$kept/moved.$name") or die "the defaults `$name` have changed again\n";
  #|    if ($now ne '') {
  #|      my $to = $beside->("$name.plist"); hold($to, $now);
  #|      held($to) eq $now && domain($name) eq $now or die "the defaults `$name` changed while being saved\n";
  #|    }
  #|    if ($old eq '') { defaults('delete', $name) }
  #|    else { defaults('import', $name, "$kept/copy/$name.plist") }
  #|    digest(domain($name)) eq $old or die "the defaults `$name` are not as they were\n";
  #|    unlink "$kept/moved.$name";
  #|  }
  #|  verify($want, $before);
  #|  !there($mark) || unlink($mark) or die "$mark: $!\n";
  #|  moved("$kept/manifest", "$kept/restored");
  #|}
  #|
  #|# Paths and system tool output are bytes. JSON::PP expects characters.
  #|sub as_text { my $s = shift; utf8::decode($s) or die "a name is not UTF-8\n"; $s }
  #|# What a key of an Info.plist says; undef where it says nothing.
  #|sub said_by { my ($plist, $key) = @_; my ($code, $out) = said('plutil', '-extract', $key, 'raw', '-o', '-', $plist); chomp $out; $code || $out eq '' ? undef : $out }
  #|# What identifies the code of the app: the hash in its signature for each
  #|# processor. A signature that leaves out the app's other files does not
  #|# identify them: then it is the checksum of all of it.
  #|sub signature {
  #|  my ($app, $sum) = @_; my (undef, undef, $sign) = said('codesign', '-dvvv', $app);
  #|  if ($sign !~ /^Sealed Resources=none$/m && $sign =~ /^Format=.*\((.+)\)$/m) {
  #|    my @for = split / /, $1;
  #|    my @all = map { my (undef, undef, $one) = said('codesign', '-dvvv', '-a', $_, $app); $one =~ /^CDHash=([0-9a-f]+)$/m ? "$_:$1" : () } @for;
  #|    return join ' ', @all if @all == @for;
  #|  }
  #|  'sum:' . ($sum // sum($app, 1))
  #|}
  #|# Which build is there, without reading all of it.
  #|sub build {
  #|  my ($path, $bundle) = @_; my $app = at($path); my $plist = "$app/Contents/Info.plist";
  #|  return { installed => JSON::PP::false } unless -f $plist;
  #|  (said_by($plist, 'CFBundleIdentifier') // '') eq $bundle or die "`$app` is not the project's app `$bundle`\n";
  #|  my $number = said_by($plist, 'CFBundleVersion');
  #|  return { version => said_by($plist, 'CFBundleShortVersionString') // $number // '', build => $number, signature => signature($app) };
  #|}
  #|# The app at a path: its version, identity and signature as macOS reads them.
  #|sub look {
  #|  my $app = at(shift); my $plist = "$app/Contents/Info.plist";
  #|  return { at => as_text($app), installed => JSON::PP::false } unless -f $plist;
  #|  my $key = sub { said_by($plist, $_[0]) }; my $sum = sum($app, 1);
  #|  my ($bad, undef, $why) = said('codesign', '--verify', '--deep', '--strict', $app); chomp $why;
  #|  my (undef, undef, $sign) = said('codesign', '-dv', $app); my ($team) = $sign =~ /^TeamIdentifier=(.*)$/m;
  #|  return { at => as_text($app), installed => JSON::PP::true, version => $key->('CFBundleShortVersionString'), build => $key->('CFBundleVersion'),
  #|    bundle_id => $key->('CFBundleIdentifier'), signed => $bad ? JSON::PP::false : JSON::PP::true, why => $bad ? $why : undef,
  #|    team => defined $team && $team ne 'not set' ? $team : undef, open => pids($app) ? JSON::PP::true : JSON::PP::false, sum => $sum, code => signature($app, $sum) };
  #|}
  #|# The process that attaches the image also detaches it. The pipe
  #|# closes even if the unpacker is killed while reading the package.
  #|sub attach {
  #|  my ($from, $mount) = @_; make_path($mount);
  #|  pipe(my $read, my $tell) && pipe(my $done, my $using) or die "no pipe: $!\n";
  #|  my $pid = fork; defined $pid or die "no process: $!\n";
  #|  if (!$pid) {
  #|    close $read; close $using; $SIG{HUP} = 'IGNORE'; POSIX::setsid() or POSIX::_exit(1);
  #|    my $ok = eval {
  #|      must('hdiutil', 'attach', '-nobrowse', '-readonly', '-noautoopen', '-mountpoint', $mount, $from);
  #|      syswrite $tell, "ready\n"; sysread $done, my $end, 1;
  #|      until_so(10, sub { (said('hdiutil', 'detach', $mount))[0] == 0 }) or must('hdiutil', 'detach', '-force', $mount);
  #|      1
  #|    };
  #|    syswrite $tell, $@ unless $ok; POSIX::_exit($ok ? 0 : 1);
  #|  }
  #|  close $tell; close $done;
  #|  my $ready = <$read>;
  #|  if (($ready // '') ne "ready\n") { close $using; waitpid($pid, 0); die $ready // "cannot attach the image\n" }
  #|  return sub {
  #|    close $using; local $/; my $why = <$read>;
  #|    waitpid($pid, 0) == $pid && !$? or die $why || "cannot detach the image\n";
  #|  }
  #|}
  #|# The app of that identifier in a package, copied out of it.
  #|sub unpacked {
  #|  my ($from, $to, $bundle) = @_; my ($in, $detach) = ($to); -e $from or die "there is no `$from`\n";
  #|  make_path("$to/app");
  #|  if (-d $from) { $from =~ s{/+$}{}; $from =~ /\.app$/ or die "`$from` is a directory and no `.app`\n"; $in = undef }
  #|  elsif ($from =~ /\.zip$/i) { $in = "$to/unzipped"; must('ditto', '-x', '-k', $from, $in) }
  #|  elsif ($from =~ /\.dmg$/i) { $in = "$to/mounted"; $detach = attach($from, $in) }
  #|  else { die "`$from` is no `.app`, `.zip` or `.dmg`\n" }
  #|  my $found = eval {
  #|    my @apps = defined $in ? grep { -d && !-l } glob(quotemeta($in) . '/*.app') : ($from);
  #|    my @ids = map { my ($c, $o) = said('plutil', '-extract', 'CFBundleIdentifier', 'raw', '-o', '-', "$_/Contents/Info.plist"); chomp $o; $c ? '' : $o } @apps;
  #|    my ($n) = grep { $ids[$_] eq $bundle } 0 .. $#apps;
  #|    defined $n or die "it holds no app `$bundle`" . (@apps ? ', but ' . join(', ', map { "`$_`" } @ids) : '') . "\n";
  #|    my $app = "$to/app/" . basename($apps[$n]); copied($apps[$n], $app); $app };
  #|  my $why = $@;
  #|  $detach->() if $detach;
  #|  die $why unless $found; look($found);
  #|}
  #|# Puts the received package's app where the app belongs, once it is the one that was checked.
  #|sub place {
  #|  my ($to, $sum) = @_; $to = directory(at($to));
  #|  gone("$kept/new"); must('ditto', '-x', '-k', "$kept/package.zip", "$kept/new");
  #|  my ($app) = glob(quotemeta("$kept/new") . '/*.app'); defined $app && sum($app, 1) eq $sum or die "the package did not arrive as it was sent\n";
  #|  hold("$kept/installed", sum($app));
  #|  make_path(dirname($to)); there($to) and die "`$to` is still there\n";
  #|  moved($app, $to);
  #|  sum($to) eq held("$kept/installed") or die "`$to` is not the app that was sent\n"; unlink "$kept/package.zip";
  #|}
  #|
  #|# A process of its own that outlives this program and the way to the device.
  #|sub apart {
  #|  my $body = shift; my $pid = fork; defined $pid or die "no process: $!\n";
  #|  if (!$pid) {
  #|    $SIG{HUP} = 'IGNORE'; POSIX::setsid() or POSIX::_exit(1);
  #|    open(STDIN, '<', '/dev/null'); open(STDOUT, '>', '/dev/null'); open(STDERR, '>', '/dev/null');
  #|    eval {
  #|      sysopen(my $busy, "$kept/worker", O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0600) or die "$!\n";
  #|      flock($busy, LOCK_EX) or die "no worker lock\n";
  #|      hold("$kept/apart", $$); close $lock;
  #|      sleep 1; $body->() if -e "$kept/apart";
  #|    }; POSIX::_exit(0);
  #|  }
  #|  until_so(10, sub { -e "$kept/apart" && held("$kept/apart") eq $pid }) or die "the way back could not be set\n";
  #|}
  #|# Killing a helper leaves any networksetup or pmset it started still
  #|# able to act. Ask it to finish and wait, even on a second undo.
  #|sub stop_apart {
  #|  return unless there("$kept/worker");
  #|  !there("$kept/apart") || unlink("$kept/apart") or die "cannot stop the helper: $!\n";
  #|  sysopen(my $busy, "$kept/worker", O_RDONLY | O_NOFOLLOW | O_NONBLOCK) or die "no worker lock: $!\n";
  #|  until_so(100, sub { flock($busy, LOCK_EX | LOCK_NB) }) or die "the helper is still at work\n";
  #|}
  #|
  #|# The network: `wifi:<device>` by its power, `service:<name>` by whether it is on.
  #|sub services {
  #|  my @all; my $one; my %seen;
  #|  for (split /\n/, must('networksetup', '-listnetworkserviceorder')) {
  #|    if ($one) {
  #|      /^\(Hardware Port: (.*), Device: (.*)\)$/ or die "cannot tell the network services apart\n";
  #|      push @all, { %$one, port => $1, dev => $2 }; $one = undef;
  #|    } elsif (/^\((\d+|\*)\) (.*)$/) {
  #|      $one = { name => $2, on => $1 ne '*' };
  #|      length($2) && !$seen{$2}++ or die "ambiguous network service name\n";
  #|    }
  #|  }
  #|  !$one or die "the list of network services ended early\n"; @all
  #|}
  #|sub is_on { my ($kind, $name) = split /:/, shift, 2;
  #|  return must('networksetup', '-getairportpower', $name) =~ /: On\s*$/ if $kind eq 'wifi';
  #|  my ($s) = grep { $_->{name} eq $name } services(); $s or die "no such network service\n"; $s->{on}; }
  #|sub turn { my ($thing, $to) = @_; my ($kind, $name) = split /:/, $thing, 2;
  #|  my @cmd = ('networksetup', $kind eq 'wifi' ? '-setairportpower' : '-setnetworkserviceenabled', $name, $to);
  #|  $kind eq 'wifi' ? must(@cmd) : admin(@cmd);
  #|  until_so(10, sub { !!is_on($thing) == ($to eq 'on') }) or die "`$name` did not turn $to\n"; }
  #|sub reconnect {
  #|  my $ok = 1;
  #|  for my $thing (@_) { eval { is_on($thing) || turn($thing, 'on'); 1 } or $ok = 0 }
  #|  $ok
  #|}
  #|
  #|sub locked {
  #|  my @states = must('ioreg', '-n', 'Root', '-d1', '-a') =~ m{<key>IOConsoleLocked</key>\s*<(true|false)\s*/>}g;
  #|  @states == 1 or die "cannot read whether the screen is locked\n";
  #|  $states[0] eq 'true'
  #|}
  #|# Only a program in the screen's own session can lock it, and one that came
  #|# over SSH is in another. So the call is made by a job of that session, its
  #|# file here and its label the change's id. It is looked up by its bare name:
  #|# launchd gives a job the system's own PATH.
  #|my $lock_call = q[ObjC.import('Foundation'); $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/login.framework').load; ObjC.bindFunction('SACLockScreenImmediate', ['int', []]); $.SACLockScreenImmediate()];
  #|sub job { hold("$kept/lock.plist", '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>Label</key>' . join('',
  #|    text($id), '<key>ProgramArguments</key><array>', (map { text($_) } '/bin/sh', '-c', 'osascript -l JavaScript -e "$1"; echo "ended $?"', 'sh', $lock_call),
  #|    '</array><key>RunAtLoad</key><true/>', map { "<key>$_</key>" . text("$kept/lock.said") } 'StandardOutPath', 'StandardErrorPath') . '</dict></plist>') }
  #|sub text { my $s = shift; my %as = ('&' => '&amp;', '<' => '&lt;', '>' => '&gt;'); $s =~ s/([&<>])/$as{$1}/g; "<string>$s</string>" }
  #|# The file goes out of the way first: a launchctl still on its way finds none.
  #|sub unload {
  #|  !there("$kept/lock.plist") || rename("$kept/lock.plist", "$kept/lock.off") or die "cannot take the lock's job away: $!\n";
  #|  return unless there("$kept/lock.off");
  #|  my $job = "gui/$</$id"; said('launchctl', 'bootout', $job);
  #|  until_so(10, sub { (said('launchctl', 'print', $job))[0] }) or die "the job that locks the screen is still there\n";
  #|  gone_file($_) for "$kept/lock.said", "$kept/lock.off";
  #|}
  #|sub gone_file { my $p = shift; !there($p) || unlink($p) or die "$p: $!\n" }
  #|sub lock_screen {
  #|  make_path($kept, { mode => 0700 }); job(); my $said = '';
  #|  my $ok = eval {
  #|    must('launchctl', 'bootstrap', "gui/$<", "$kept/lock.plist");
  #|    until_so(20, sub { $said = held("$kept/lock.said") if there("$kept/lock.said"); $said =~ /^ended \d+$/m }) or die "macOS did not run the job that locks the screen\n";
  #|    $said =~ /^(-?\d+)$/m or die 'the call that locks the screen gave no answer: ' . ((split /\n/, $said)[0]) . "\n";
  #|    !$1 or die "macOS refused to lock the screen: it answered $1\n";
  #|    until_so(10, \&locked) or die "macOS did not lock the screen\n"; 1
  #|  };
  #|  my $why = $@; unload(); $ok or die $why;
  #|}
  #|# Screen Sharing's client keeps a log of what it types, and will not type
  #|# without one it can make private. It and a picture are in a directory of
  #|# the change's own, gone after; one cut off leaves it to `clean`.
  #|sub sharing {
  #|  my $do = shift; my $dir = "$kept/vnc"; gone($dir); make_path($kept, $dir, { mode => 0700 });
  #|  my $ok = eval { $do->($dir); 1 }; my $why = $@; gone($dir); $ok or die $why;
  #|}
  #|sub vnc { my ($dir, $server, $password, @what) = @_;
  #|  local @ENV{qw(CUA_VNC_SERVER CUA_VNC_USER CUA_VNC_PASSWORD CUA_VNC_LOG)} = ($server, (getpwuid $<)[0], $password, "$dir/log");
  #|  must('cua-driver', 'permissions', 'vnc', @what) }
  #|# All that unlocking needs, with nothing typed. A picture proves the
  #|# server, the user and the password.
  #|sub can_unlock { sharing(sub { my $dir = shift;
  #|  vnc($dir, '127.0.0.1', $secret, 'shot', "$dir/screen.png");
  #|  unlink "$dir/screen.png" or die "cannot remove the screen sharing check\n" }) }
  #|# `type-env` opens its log before it connects: sent with no password to a
  #|# port where nothing answers, it fails there, and the log it leaves proves
  #|# the rest. Apart from the above, since what fails with a password is told
  #|# without its words.
  #|sub can_type { sharing(sub { my $dir = shift; local $ENV{ROADTEST_NOTHING} = 'nothing';
  #|  eval { vnc($dir, '127.0.0.1:1', 'none', 'type-env', 'ROADTEST_NOTHING') };
  #|  there("$dir/log") or die $@ || "`cua-driver` kept no log of its own\n" }) }
  #|# What of it can be read with neither the password nor a file made.
  #|sub unlock_look {
  #|  (said('cua-driver', '--version'))[0] and die "`cua-driver` is not there\n";
  #|  (said('nc', '-z', '-G', '3', '127.0.0.1', '5900'))[0] and die "Screen Sharing is not on\n"; 1
  #|}
  #|sub unlock {
  #|  unload(); return unless locked();
  #|  said('caffeinate', '-u', '-t', '2');
  #|  return unless locked(); # Its person may already have unlocked it while waking.
  #|  sharing(sub { vnc($_[0], '127.0.0.1', $secret, 'type-env', 'CUA_VNC_PASSWORD') });
  #|  until_so(15, sub { !locked() }) or die "the screen is still locked\n";
  #|}
  #|sub wake_set { must('pmset', '-g', 'sched') =~ /by '\Q$id\E'/ }
  #|sub sleeptime { my ($at) = must('sysctl', '-n', 'kern.sleeptime') =~ /sec = (\d+)/; $at // 0 }
  #|
  #|my $input = <<'JS';
  #|function run(argv) {
  #|  ObjC.import('Carbon');
  #|  const get = (s, k) => { const v = $.TISGetInputSourceProperty(s, k); return v ? ObjC.castRefToObject(v).js : null };
  #|  const list = ObjC.castRefToObject($.TISCreateInputSourceList($(), false)), all = [];
  #|  for (let i = 0; i < list.count; i++) { const s = list.objectAtIndex(i);
  #|    if (get(s, $.kTISPropertyInputSourceCategory) == 'TISCategoryKeyboardInputSource' && get(s, $.kTISPropertyInputSourceIsSelectCapable))
  #|      all.push({ s, id: get(s, $.kTISPropertyInputSourceID), mode: get(s, $.kTISPropertyInputSourceType) == 'TISTypeKeyboardInputMode' }) }
  #|  if (argv[0] == 'select') { const to = all.find(x => x.id == argv[1]); if (!to) throw new Error('it is not among the input sources');
  #|    return String($.TISSelectInputSource(to.s)) }
  #|  const now = get($.TISCopyCurrentKeyboardInputSource(), $.kTISPropertyInputSourceID), others = all.filter(x => x.id != now);
  #|  const other = others.find(x => x.mode) || others[0];
  #|  return JSON.stringify({ now, other: other ? other.id : null });
  #|}
  #|JS
  #|sub inputs { my $a = $json->decode(must('osascript', '-l', 'JavaScript', '-e', $input, 'look'));
  #|  length($a->{now} // '') or die "cannot read the current input method\n"; $a }
  #|sub choose { my ($to, $from) = @_; my $now = inputs()->{now};
  #|  return if $now eq $to; $now eq $from or die "the input method changed again\n";
  #|  must('osascript', '-l', 'JavaScript', '-e', $input, 'select', $to);
  #|  until_so(5, sub { inputs()->{now} eq $to }) or die "the input method `$to` was not taken\n"; }
  #|
  #|# macpermit's answer; 40 is one that stopped short and says why.
  #|sub permit { my ($code, $out, $err) = said('macpermit', '--json', @_); die "`macpermit` is not there\n" if $code == 127;
  #|  my $a = eval { $json->decode($out) } // {};
  #|  if ($code) { my ($p) = grep { $_->{why} } @{ $a->{permissions} // [] };
  #|    die 'macpermit: ' . ($p ? "$p->{why}; $p->{left}" : $a->{error} // "it exited $code") . "\n" }
  #|  $a }
  #|sub holds {
  #|  my $app = shift; my $a = permit('status', $app);
  #|  if (defined(my $path = $a->{app}{path})) {
  #|    utf8::encode($path); $path eq $app or die "macpermit reported another app's permissions\n";
  #|  }
  #|  ref $a->{holds} eq 'ARRAY' or die "macpermit did not report the app's permissions\n";
  #|  my %states;
  #|  for (@{ $a->{holds} }) {
  #|    my ($p, $s) = @$_{qw(permission state)};
  #|    length($p // '') && length($s // '') && !exists $states{$p} or die "unclear permission status\n";
  #|    $states{$p} = $s;
  #|  }
  #|  %states
  #|}
  #|
  #|my %reads = (
  #|  placed => \&placed,
  #|  'data-state' => \&data_state,
  #|  running => sub { my $app = target(splice @_, 0, 3); movable($_) for @_; pids($app) ? "open\n" : "closed\n" },
  #|  net => sub { join '', map { "$_ " . (is_on($_) ? 'on' : 'off') . "\n" } @_ },
  #|  screen => sub { locked() ? "locked\n" : "unlocked\n" },
  #|  awake => sub { (locked() ? 'locked' : 'unlocked') . ', wake ' . (wake_set() ? 'set' : 'not set') . "\n" },
  #|  input => sub { inputs()->{now} . "\n" },
  #|  permits => sub { my $app = installed(splice @_, 0, 3); my %h = holds($app); join '', map { "$_ " . ($h{$_} // 'absent') . "\n" } @_ },
  #|);
  #|my %asks = (
  #|  'home-key' => \&home_key,
  #|  look => sub { look(target(@_)) }, build => \&build, unpack => \&unpacked,
  #|  pack => sub { must('ditto', '-c', '-k', '--sequesterRsrc', '--keepParent', @_); 1 },
  #|  walks => sub { my $dir = directory("$root/new-user/$_[0]"); [ map { as_text($_) } sort grep { !-l && -d } glob(quotemeta($dir) . '/*') ] },
  #|  'net-look' => sub { my @t; for (grep { $_->{on} && $_->{dev} ne '' } services()) {
  #|      if ($_->{port} eq 'Wi-Fi') { push @t, "wifi:$_->{dev}" if is_on("wifi:$_->{dev}") }
  #|      else { push @t, as_text("service:$_->{name}") if (said('ifconfig', $_->{dev}))[1] =~ /^\s+inet (?!169\.254)/m } } \@t },
  #|  'input-look' => \&inputs, 'permit-look' => sub { +{ holds(installed(@_)) } },
  #|  'asks-after-sleep' => sub { my (undef, $o, $e) = said('sysadminctl', '-screenLock', 'status'); "$o$e" =~ /screenLock is off/i ? JSON::PP::false : JSON::PP::true },
  #|  'can-admin' => sub { admin('/usr/bin/true'); 1 },
  #|  'admin-look' => sub { my $user = (getpwuid $<)[0]; (said('dseditgroup', '-o', 'checkmember', '-m', $user, 'admin'))[0] and die "its user is not an administrator\n"; 1 },
  #|  'unlock-look' => \&unlock_look,
  #|);
  #|my %does = (
  #|  quit => sub { quit(installed(@_)) }, aside => \&aside, place => \&place,
  #|  receive => sub { make_path($kept, { mode => 0700 });
  #|    sysopen(my $f, "$kept/package.zip", O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0600) or die "$kept: $!\n";
  #|    while (1) { my $n = sysread STDIN, my $part, 1 << 20; defined $n or die "reading the package: $!\n";
  #|      last unless $n; print $f $part or die "$kept: $!\n" }
  #|    saved($f, "$kept/package.zip"); sync_parent("$kept/package.zip") },
  #|  kill => sub { my @p = pids(installed(@_)) or die "the app is not running\n"; kill KILL => @p; my %old = map { $_ => 1 } @p;
  #|    until_so(10, sub { !grep { $old{$_} } pids($_[0]) }) or die "the app did not end\n" },
  #|  'net-cut' => sub { my ($seconds, @things) = @_; make_path($kept, { mode => 0700 });
  #|    apart(sub {
  #|      my $end = time + $seconds;
  #|      my $cut = eval { for (@things) { last unless -e "$kept/apart"; turn($_, 'off') } hold("$kept/net", 'off'); 1 };
  #|      sleep 1 while $cut && time < $end && -e "$kept/apart";
  #|      my $back;
  #|      for (1 .. 60) { last if $back = reconnect(@things); sleep 2 }
  #|      hold("$kept/net", $cut && $back ? 'back' : 'failed to cut and restore the network');
  #|    }) },
  #|  'net-said' => sub { print -e "$kept/net" ? held("$kept/net") : 'set' },
  #|  'can-unlock' => \&can_unlock, 'can-type' => \&can_type, lock => \&lock_screen,
  #|  sleep => sub { my $seconds = shift; make_path($kept, { mode => 0700 });
  #|    my $when = POSIX::strftime('%m/%d/%y %H:%M:%S', localtime(time + $seconds));
  #|    hold("$kept/wake", $when); hold("$kept/slept", sleeptime());
  #|    admin('pmset', 'schedule', 'wake', $when, $id); wake_set() or die "macOS did not take the time to wake at\n";
  #|    apart(sub { said('pmset', 'sleepnow') }) },
  #|  slept => sub { print sleeptime() > held("$kept/slept") && !wake_set() ? 'yes' : 'no' },
  #|  'input-other' => \&choose,
  #|  'permit-off' => sub { my $app = installed(splice @_, 0, 3); my @p = @_; my %before = holds($app);
  #|    ($before{$_} // '') eq 'on' or die "a permission changed before it could be switched off\n" for @p;
  #|    permit('off', $app, map { "--$_" } map { tr/_/-/r } @p);
  #|    my %h = holds($app); /^(off|absent)$/ or die "a permission is still on\n" for map { $h{$_} // 'absent' } @p },
  #|);
  #|my %backs = (
  #|  back => \&back,
  #|  open => sub { my $app = installed(@_); return if pids($app); must('open', '-g', $app); until_so(15, sub { scalar pids($app) }) or die "the app did not open\n" },
  #|  'net-back' => sub { stop_apart(); reconnect(@_) or die "the network did not come back\n" },
  #|  unlock => \&unlock,
  #|  'sleep-back' => sub { stop_apart(); admin('pmset', 'schedule', 'cancel', 'wake', held("$kept/wake"), $id) if -e "$kept/wake" && wake_set(); unlock() if $_[0] eq 'unlocked' },
  #|  'input-back' => \&choose,
  #|  'permit-on' => sub { my $app = installed(splice @_, 0, 3); my %h = holds($app);
  #|    my @off = grep { ($h{$_} // '') ne 'on' } @_;
  #|    ($h{$_} // 'absent') =~ /^(off|absent)\z/ or die "a permission changed again; check it by hand\n" for @off;
  #|    permit('on', $app, map { "--$_" } map { tr/_/-/r } @off) if @off },
  #|  # Only once all is back; a change that comes to it later finds the door shut.
  #|  clean => sub {
  #|    !there($mark) && !there("$kept/manifest") or die "it is still aside\n";
  #|    if (@_ && !there($ended)) {
  #|      my $want = plan(shift);
  #|      verify($want, held("$kept/restored")) if there("$kept/restored");
  #|      for my $n (0 .. $#{ $want->{paths} }) { there("$kept/original/$n") and die "an original is still aside in `$kept`\n" }
  #|      if (there("$kept/replacement")) {
  #|        sum("$kept/replacement") eq held("$kept/installed") or die "the replacement app in `$kept` has changed\n";
  #|      }
  #|    }
  #|    stop_apart(); unload(); make_path(dirname($ended), { mode => 0700 }); hold($ended, ''); gone($kept); unlink "$mark.new";
  #|    for (changes_in(dirname($ended))) {
  #|      my $old = "$root/ended/$_"; unlink $old if there($old) && -f _ && -z _ && -M _ > 7
  #|    } },
  #|);
  #|
  #|eval {
  #|  defined $home && $home =~ m{^/.+} && -d $home && Cwd::realpath($home) ne '/' or die "no home directory\n";
  #|  if ($verb =~ s/^secret://) { $secret = <STDIN> // ''; chomp $secret }
  #|  if (my $ask = $asks{$verb}) { print $json->encode($ask->(@args)); return 1 }
  #|  $id = shift @args;
  #|  if ($id =~ /^$change\z/) {
  #|    $1 eq home_key() or die "this change belongs to another home\n";
  #|  } elsif ($verb ne 'data-state' || $id !~ /^(?:state|$earlier)\z/) { die "unknown change name\n" }
  #|  ($kept, $mark, $ended) = map { "$root/$_/$id" } qw(kept aside ended);
  #|  # One at a time on a device: a command cut off may have left one still at work.
  #|  my $quiet = $reads{$verb} || $verb eq 'slept' || $verb eq 'net-said';
  #|  directory($root);
  #|  make_path($root, { mode => 0700 }) unless $quiet;
  #|  if (!$quiet || there("$root/lock")) {
  #|    sysopen($lock, "$root/lock", O_NOFOLLOW | ($quiet ? O_RDONLY : O_CREAT | O_RDWR), 0600) or die "$root/lock: $!\n";
  #|    until_so(100, sub { flock $lock, LOCK_EX | LOCK_NB }) or die "another change is still at work there\n";
  #|  }
  #|  directory($_) for $kept, "$kept/copy", "$kept/original", dirname($mark), dirname($ended);
  #|  if (my $read = $reads{$verb}) { print $read->(@args); return 1 }
  #|  if (my $do = $does{$verb}) { -e $ended and die "its command has ended\n"; $do->(@args); return 1 }
  #|  my $back = $backs{$verb} or die "no `$verb`\n"; $back->(@args); 1;
  #|} or do { my $why = $@; $why =~ s/\s+/ /g; print STDERR "$why\n"; exit 1 };

///|
fn by_hand(
  verb : String,
  rest : Array[String],
  actions~ : String = hand,
  password~ : Bool = false,
) -> Array[String] {
  let verb = if password { "secret:\{verb}" } else { verb }
  ["/usr/bin/perl", "-e", hand_start + "\n" + actions, "--", verb, ..rest]
}

///|
/// Runs `verb` of [hand] on `device` and answers what it prints; refuses
/// `code` with what it says and `fix` where it cannot be done. A `secret` is
/// read from its stdin alone, `file` is one of this host given to it there.
async fn World::by_hand(
  self : World,
  device : @device.Device,
  verb : String,
  rest : Array[String],
  what~ : String,
  limit~ : Int32 = 60,
  secret? : Secret,
  file? : String,
  code~ : @core.Refusal = Failed,
  fix~ : String = "see to it on the device, then the command again",
) -> String {
  let argv = by_hand(verb, rest, password=secret is Some(_))
  let ran = self.run(device, argv, limit~, secret?, file?)
  if ran.code == 0 {
    return ran.out
  }
  let why = if ran.code == 124 {
    "it did not end within \{limit} s"
  } else {
    last_line(ran.err)
  }
  refuse(code, "\{what} on `\{device.name}` failed: \{why}", fix)
}

///|
/// The JSON `verb` of [hand] answers.
async fn World::asked(
  self : World,
  device : @device.Device,
  verb : String,
  rest : Array[String],
  what~ : String,
  limit? : Int32,
  code? : @core.Refusal,
  fix? : String,
) -> Json {
  @json.parse(self.by_hand(device, verb, rest, what~, limit?, code?, fix?))
}

///|
/// The name of one change: its own on every device, and nobody's.
fn World::new_id(self : World) -> String raise {
  let suffix = self.store.read(tx => {
    tx.query("SELECT lower(hex(randomblob(16)))", [])[0].text(0)
  })
  "roadtest-\{@async.now()}-\{suffix}"
}

///|
/// Even if the device name stays the same, the store can have been
/// moved to another home. Check the original one on every call.
async fn World::change_id(self : World, device : @device.Device) -> String {
  let home = self.asked(device, "home-key", [], what="identifying the home")
  guard home is String(home) else { fail("cannot identify the home") }
  "\{self.new_id()}-\{home}"
}

///|
/// A change made and put back by verbs of [hand], each given the change's
/// `id` and then its own.
fn by_hand_change(
  id : String,
  what~ : String,
  read~ : (String, Array[String]),
  back~ : (String, Array[String]),
  password~ : Bool = false,
  left~ : Bool,
) -> Change {
  {
    what,
    read: by_hand(read.0, [id, ..read.1]),
    back: by_hand(back.0, [id, ..back.1], password~),
    clean: by_hand("clean", [id]),
    password,
    left,
  }
}

///|
/// The path and identity checked on the device before acting on the app.
fn target(app : @project.App) -> Array[String] raise {
  [installed_at(app), app.bundle_id, app.team.unwrap_or("")]
}

///|
/// Closes the app when it is open, its way back that it is opened
/// again: what is moved or replaced must not change meanwhile.
async fn World::close_app(
  self : World,
  device : @device.Device,
  act : @device.Act,
  app : @project.App,
  move_id : String,
  agreed~ : Bool,
) -> Unit {
  let id = "\{move_id}-quit"
  let which = target(app)
  let paths = if act is MoveData { app.data } else { [] }
  let running = self.by_hand(
    device,
    "running",
    [id, ..which, ..paths],
    what="seeing whether the app is open",
  )
  if running.trim() == "closed" {
    return
  }
  if running.trim() != "open" || (act is Install && device.tier is Own) {
    refuse(
      Failed,
      "the app is not known to be closed on `\{device.name}`",
      "ask its person to close it there, then the command again",
    )
  }
  let change = by_hand_change(
    id,
    what="the app was open, and is closed",
    read=("running", which),
    back=("open", [..which, move_id]),
    left=true,
  )
  self.change(device, act, change, agreed~, expected="open\n", _ => {
    self.by_hand(device, "quit", [id, ..which], what="closing the app")
    |> ignore
  })
}

///|
/// The move for which this undo would reopen an app. The undo of a
/// deliberate kill has no such dependency.
fn closed_for(undo : @journal.Undo) -> String? {
  match undo.back {
    [.., "open", _, _, _, _, move_id] => Some(move_id)
    _ => None
  }
}

///|
/// Finish the pair when a move failed or a walk ended, without undoing
/// any other change. A move still owed must come back first.
async fn World::reopen(
  self : World,
  device : @device.Device,
  move_id : String,
) -> Unit {
  let pending = self.store.read(tx => open_undos(tx, Some(device.name)))
  if pending.iter().find_first(undo => closed_for(undo) == Some(move_id))
    is Some(undo) &&
    self.claim(undo, self.me(), dry_run=false, latest=undo.id) &&
    self.put_back(undo) is Some(problem) {
    refuse(
      UndoOpen,
      "the app is still closed: \{problem}",
      "run `\{@core.binary} undo one \{undo.id}`",
    )
  }
}

///|
/// Where the project's app is installed, for a command that replaces it;
/// refuses an app that is a part of macOS.
fn replaced_at(app : @project.App) -> String raise {
  if app.of_the_system() {
    refuse(
      Failed,
      "`\{app.name}` is a part of macOS, which nothing here installs or removes",
      "test it as it is; a case that needs it installed anew says why in `does_not_apply`",
    )
  }
  installed_at(app)
}

///|
/// Where the project's app is installed on a Mac; refuses `not_on_iphone`
/// for an app that is an iPhone's.
fn installed_at(app : @project.App) -> String raise {
  match app.installed {
    Some(at) => at
    None =>
      refuse(
        NotOnIphone,
        "`\{app.name}` is an iPhone app",
        "record the case `untested`: this `\{@core.binary}` cannot do it on an iPhone",
      )
  }
}
