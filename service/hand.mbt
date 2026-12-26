///|
/// What changes a device and puts it back, run there by the system's Perl:
/// one program, so that a way back in the store is whole in itself and
/// needs nothing installed on the device. Its first argument says what to
/// do:
///
/// - what only asks (`look`, `unpack`, `net-look`…) answers one JSON value,
///   and leaves nothing on the device;
/// - the others name the change by its id. A read answers one line that is
///   the same before and after; what does or undoes a change is safe to run
///   twice, and one runs at a time on a device.
///
/// It keeps its own under `~/.local/share/roadtest` there: `kept/<id>` the
/// verified copies, `aside/<id>` that something is moved, `ended/<id>` that
/// a change is closed, after which a command cut off cannot make it any
/// more, and `new-user/` what a walk made. A failure is its last line on
/// stderr.
let hand : String =
  #|use strict; use warnings;
  #|use Digest::SHA; use Fcntl qw(:flock :DEFAULT); use File::Basename; use File::Find;
  #|use File::Path qw(make_path remove_tree); use JSON::PP; use POSIX ();
  #|$| = 1; $SIG{PIPE} = 'IGNORE';
  #|my $home = $ENV{HOME};
  #|$ENV{PATH} = join ':', $ENV{PATH} // '', '/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin', "$home/homebrew/bin", "$home/.local/bin";
  #|my $json = JSON::PP->new->utf8->canonical->allow_nonref;
  #|my ($verb, @args) = @ARGV;
  #|my $root = "$home/.local/share/roadtest";
  #|my ($id, $kept, $mark, $ended, $lock, $secret);
  #|
  #|# What a program says: its exit code, stdout, stderr. A reference first is its stdin.
  #|sub said {
  #|  my $in = ref $_[0] ? ${ shift() } : ''; my @cmd = @_;
  #|  open(my $err, '+>', undef) or die "no temporary file: $!\n";
  #|  pipe(my $r, my $w); pipe(my $ir, my $iw);
  #|  my $pid = fork; defined $pid or die "no process: $!\n";
  #|  if (!$pid) {
  #|    open(STDIN, '<&', $ir); open(STDOUT, '>&', $w); open(STDERR, '>&', $err);
  #|    close $_ for $r, $w, $ir, $iw;
  #|    { no warnings; exec { $cmd[0] } @cmd; } POSIX::_exit(127);
  #|  }
  #|  close $w; close $ir; print $iw $in; close $iw;
  #|  my $out = do { local $/; <$r> } // ''; waitpid $pid, 0;
  #|  my $code = $? & 127 ? 128 + ($? & 127) : $? >> 8;
  #|  seek $err, 0, 0; my $said = do { local $/; <$err> } // '';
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
  #|sub admin { must(\"$secret\n", 'sudo', '-k', '-S', '-p', '', '--', @_) }
  #|sub at { my $p = shift; $p =~ s{^~/}{$home/}; $p }
  #|sub there { my @s = lstat $_[0]; @s || $!{ENOENT} or die "$_[0]: $!\n"; scalar @s }
  #|# Check every component, including ones made since the change began.
  #|sub directory {
  #|  my $path = shift; my $base = index($path, "$home/") == 0 ? $home : '';
  #|  $base ne '' || $path =~ m{^/Applications/} or die "unexpected directory `$path`\n";
  #|  for my $part (split '/', substr($path, length($base) + 1), -1) {
  #|    length($part) && $part ne '.' && $part ne '..' or die "unexpected directory `$path`\n";
  #|    $base .= "/$part"; next unless there($base);
  #|    -d _ or die "`$base` is a link or is not a directory\n";
  #|  }
  #|  $path
  #|}
  #|sub held { open(my $f, '<', $_[0]) or die "$_[0]: $!\n"; local $/; <$f> }
  #|# Written whole or not at all, and on the disk before anything goes on.
  #|sub hold {
  #|  my ($to, $text) = @_;
  #|  open(my $f, '>', "$to.new") or die "$to: $!\n";
  #|  print $f $text; $f->flush; $f->sync; close $f or die "$to: $!\n";
  #|  rename "$to.new", $to or die "$to: $!\n";
  #|}
  #|sub until_so { my ($seconds, $so) = @_; my $end = time + $seconds;
  #|  while (1) { return 1 if $so->(); return 0 if time >= $end; select undef, undef, undef, 0.1 } }
  #|
  #|# One checksum of a file or directory whole: names, modes, links, contents. '' when there is none.
  #|sub sum {
  #|  my $top = shift; return '' unless there($top);
  #|  my $all = Digest::SHA->new(256); local $SIG{__WARN__} = sub { die @_ };
  #|  find({ no_chdir => 1, preprocess => sub { sort @_ }, wanted => sub {
  #|    my $n = $File::Find::name; return if basename($n) eq '.DS_Store';
  #|    my @s = lstat $n or die "$n: $!\n"; return if -S _ || -p _;
  #|    my $what = -l _ ? readlink $n : -f _ ? Digest::SHA->new(256)->addfile($n, 'b')->hexdigest : '';
  #|    $all->add(join("\0", substr($n, length $top), sprintf('%o', $s[2]), $what) . "\n");
  #|  } }, $top);
  #|  $all->hexdigest;
  #|}
  #|# Moves within a volume at once; '' says it is another volume.
  #|sub moved { my ($from, $to) = @_; return 1 if rename $from, $to;
  #|  die "`$from` cannot be moved: $!" . asks() . "\n" unless $!{EXDEV}; '' }
  #|sub asks { $!{EPERM} || $!{EACCES} ? '; ask its person to allow the program that runs roadtest there App Management and Full Disk Access (System Settings, Privacy & Security), or to do it as an administrator' : '' }
  #|sub copied { my ($from, $to) = @_;
  #|  my ($code) = said('ditto', '--clone', $from, $to); must('ditto', $from, $to) if $code;
  #|  sum($from) eq sum($to) or die "the copy of `$from` is not the same as it\n"; }
  #|sub gone { my $p = shift; return unless there($p); remove_tree($p, { error => \my $e });
  #|  if (there($p)) { my ($why) = map { values %$_ } @{ $e || [] }; die "`$p` cannot be deleted: " . ($why // $!) . "\n" } }
  #|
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
  #|# A defaults domain as its plist, '' for one that holds nothing.
  #|sub domain { my $out = must('defaults', 'export', $_[0], '-'); $out =~ m{<dict/>\s*</plist>} ? '' : $out }
  #|
  #|# Moves every path and domain away, a verified copy of each made before anything is touched.
  #|sub aside {
  #|  my %want = %{ $json->decode(shift) };
  #|  utf8::encode($_) for @{ $want{app} }, @{ $want{paths} };
  #|  my $app = target(@{ $want{app} }); closed($app);
  #|  my @paths; my @domains; my $i = 0;
  #|  make_path("$kept/copy", "$kept/original", dirname($mark), { mode => 0700 });
  #|  for (@{ $want{paths} }) {
  #|    my $at = directory(at($_));
  #|    copied($at, "$kept/copy/$i") if there($at);
  #|    push @paths, { at => $at, was => sum($at) }; $i++;
  #|  }
  #|  for (@{ $want{domains} }) {
  #|    my $was = domain($_); hold("$kept/copy/$_.plist", $was);
  #|    domain($_) eq $was && held("$kept/copy/$_.plist") eq $was or die "the defaults `$_` change while they are copied\n";
  #|    push @domains, { name => $_, was => $was };
  #|  }
  #|  closed(target(@{ $want{app} }));
  #|  hold($mark, ''); hold("$kept/manifest", $json->encode({ app => $want{app}, manual => $want{manual}, away => at($want{away}), paths => \@paths, domains => \@domains }));
  #|  for my $n (0 .. $#paths) {
  #|    my $at = directory($paths[$n]{at}); next unless there($at);
  #|    unless (moved($at, "$kept/original/$n")) { hold("$kept/moved.$n", ''); gone($at) }
  #|  }
  #|  for (@domains) { next if $_->{was} eq '';
  #|    hold("$kept/moved.$_->{name}", ''); must('defaults', 'delete', $_->{name});
  #|    domain($_->{name}) eq '' or die "the defaults `$_->{name}` are still there\n"; }
  #|}
  #|# Puts back what `aside` moved, each verified; what is there meanwhile goes to its own place, never mixed in.
  #|sub back {
  #|  if (!-e "$kept/manifest") {
  #|    -d $kept || !-e $mark or die "its copy, `$kept`, is gone\n";
  #|    unlink $mark; return; # Nothing was moved, or all is back.
  #|  }
  #|  my %m = %{ $json->decode(held("$kept/manifest")) };
  #|  directory($_->{at}) for @{ $m{paths} };
  #|  directory($m{away}) if length $m{away};
  #|  my $app = target(@{ $m{app} }); $m{manual} ? closed($app) : quit($app);
  #|  my $away; my $beside = sub { my $name = shift;
  #|    if (!$away) { my $n = 1; $n++ while there("$m{away}/$id-$n"); $away = directory("$m{away}/$id-$n"); make_path($away, { mode => 0700 }) }
  #|    "$away/$name" };
  #|  for my $n (0 .. $#{ $m{paths} }) {
  #|    my ($at, $was) = @{ $m{paths}[$n] }{qw(at was)}; my $orig = directory("$kept/original/$n");
  #|    directory($at);
  #|    if (there($orig) && sum($orig) ne $was) { hold("$kept/moved.$n", ''); gone($orig) }
  #|    my $first = there($orig); next unless $first || -e "$kept/moved.$n" || ($was eq '' && there($at));
  #|    unless (!$first && $was ne '' && sum($at) eq $was) {
  #|      if (there($at)) {
  #|        if ($m{away} eq '') { gone($at) }
  #|        else { my $to = $beside->("$n-" . basename($at)); moved($at, $to) or do { copied($at, $to); gone($at) } }
  #|      }
  #|      make_path(dirname($at));
  #|      if ($first && !moved($orig, $at)) { hold("$kept/moved.$n", ''); $first = 0 }
  #|      if (!$first && $was ne '') { sum("$kept/copy/$n") eq $was or die "the copy of `$at` was changed\n"; copied("$kept/copy/$n", $at) }
  #|    }
  #|    sum($at) eq $was or die "`$at` is not as it was\n"; unlink "$kept/moved.$n";
  #|  }
  #|  for (@{ $m{domains} }) {
  #|    my ($name, $was) = @$_{qw(name was)}; my $now = domain($name);
  #|    next unless -e "$kept/moved.$name" || ($was eq '' && $now ne '');
  #|    if ($now ne $was) {
  #|      hold($beside->("$name.plist"), $now) if $now ne '';
  #|      must('defaults', 'delete', $name) if $now ne '';
  #|      must('defaults', 'import', $name, "$kept/copy/$name.plist") if $was ne '';
  #|      domain($name) eq $was or die "the defaults `$name` are not as they were\n";
  #|    }
  #|    unlink "$kept/moved.$name";
  #|  }
  #|  unlink "$kept/manifest" or die "$kept/manifest: $!\n"; unlink $mark;
  #|}
  #|
  #|# The app at a path: its version, identity and signature as macOS reads them.
  #|sub look {
  #|  my $app = at(shift); my $plist = "$app/Contents/Info.plist";
  #|  return { at => $app, installed => JSON::PP::false } unless -f $plist;
  #|  my $key = sub { my ($code, $out) = said('plutil', '-extract', $_[0], 'raw', '-o', '-', $plist); chomp $out; $code ? undef : $out };
  #|  my ($bad, undef, $why) = said('codesign', '--verify', '--deep', '--strict', $app); chomp $why;
  #|  my (undef, undef, $sign) = said('codesign', '-dv', $app); my ($team) = $sign =~ /^TeamIdentifier=(.*)$/m;
  #|  return { at => $app, installed => JSON::PP::true, version => $key->('CFBundleShortVersionString'), build => $key->('CFBundleVersion'),
  #|    bundle_id => $key->('CFBundleIdentifier'), signed => $bad ? JSON::PP::false : JSON::PP::true, why => $bad ? $why : undef,
  #|    team => defined $team && $team ne 'not set' ? $team : undef, open => pids($app) ? JSON::PP::true : JSON::PP::false, sum => sum($app) };
  #|}
  #|# The app of that identifier in a package, copied out of it.
  #|sub unpacked {
  #|  my ($from, $to, $bundle) = @_; my ($in, $mount) = ($to); -e $from or die "there is no `$from`\n";
  #|  make_path("$to/app");
  #|  if (-d $from) { $from =~ s{/+$}{}; $from =~ /\.app$/ or die "`$from` is a directory and no `.app`\n"; $in = undef }
  #|  elsif ($from =~ /\.zip$/i) { $in = "$to/unzipped"; must('ditto', '-x', '-k', $from, $in) }
  #|  elsif ($from =~ /\.dmg$/i) { $in = $mount = "$to/mounted"; make_path($mount); must('hdiutil', 'attach', '-nobrowse', '-readonly', '-noautoopen', '-mountpoint', $mount, $from) }
  #|  else { die "`$from` is no `.app`, `.zip` or `.dmg`\n" }
  #|  my $found = eval {
  #|    my @apps = defined $in ? grep { -d && !-l } glob(quotemeta($in) . '/*.app') : ($from);
  #|    my @ids = map { my ($c, $o) = said('plutil', '-extract', 'CFBundleIdentifier', 'raw', '-o', '-', "$_/Contents/Info.plist"); chomp $o; $c ? '' : $o } @apps;
  #|    my ($n) = grep { $ids[$_] eq $bundle } 0 .. $#apps;
  #|    defined $n or die "it holds no app `$bundle`" . (@apps ? ', but ' . join(', ', map { "`$_`" } @ids) : '') . "\n";
  #|    my $app = "$to/app/" . basename($apps[$n]); copied($apps[$n], $app); $app };
  #|  my $why = $@;
  #|  if ($mount) { until_so(10, sub { (said('hdiutil', 'detach', $mount))[0] == 0 }) or must('hdiutil', 'detach', '-force', $mount) }
  #|  die $why unless $found; look($found);
  #|}
  #|# Puts the received package's app where the app belongs, once it is the one that was checked.
  #|sub place {
  #|  my ($to, $sum) = @_; $to = directory(at($to));
  #|  gone("$kept/new"); must('ditto', '-x', '-k', "$kept/package.zip", "$kept/new");
  #|  my ($app) = glob(quotemeta("$kept/new") . '/*.app'); defined $app && sum($app) eq $sum or die "the package did not arrive as it was sent\n";
  #|  make_path(dirname($to)); there($to) and die "`$to` is still there\n";
  #|  moved($app, $to) or copied($app, $to);
  #|  sum($to) eq $sum or die "`$to` is not the app that was sent\n"; unlink "$kept/package.zip";
  #|}
  #|
  #|# A process of its own that outlives this program and the way to the device.
  #|sub apart {
  #|  my $body = shift; my $pid = fork; defined $pid or die "no process: $!\n";
  #|  if (!$pid) {
  #|    POSIX::setsid(); close $lock if $lock; $SIG{HUP} = 'IGNORE';
  #|    open(STDIN, '<', '/dev/null'); open(STDOUT, '>', '/dev/null'); open(STDERR, '>', '/dev/null');
  #|    eval { hold("$kept/apart", $$); $body->() }; POSIX::_exit(0);
  #|  }
  #|  until_so(10, sub { -e "$kept/apart" && held("$kept/apart") eq $pid }) or die "the way back could not be set\n";
  #|}
  #|sub stop_apart {
  #|  return unless -e "$kept/apart"; my $pid = held("$kept/apart");
  #|  my (undef, $what) = said('ps', '-ww', '-o', 'command=', '-p', $pid);
  #|  kill KILL => $pid if index($what, $id) >= 0; unlink "$kept/apart";
  #|}
  #|
  #|# The network: `wifi:<device>` by its power, `service:<name>` by whether it is on.
  #|sub services {
  #|  my @all; my $one;
  #|  for (split /\n/, must('networksetup', '-listnetworkserviceorder')) {
  #|    if (/^\((\d+|\*)\) (.*)$/) { $one = { name => $2, on => $1 ne '*' } }
  #|    elsif ($one && /^\(Hardware Port: (.*), Device: (.*)\)$/) { push @all, { %$one, port => $1, dev => $2 }; $one = undef }
  #|  } @all;
  #|}
  #|sub is_on { my ($kind, $name) = split /:/, shift, 2;
  #|  return must('networksetup', '-getairportpower', $name) =~ /: On\s*$/ if $kind eq 'wifi';
  #|  my ($s) = grep { $_->{name} eq $name } services(); $s && $s->{on}; }
  #|sub turn { my ($thing, $to) = @_; my ($kind, $name) = split /:/, $thing, 2;
  #|  my @cmd = ('networksetup', $kind eq 'wifi' ? '-setairportpower' : '-setnetworkserviceenabled', $name, $to);
  #|  $kind eq 'wifi' ? must(@cmd) : admin(@cmd);
  #|  until_so(10, sub { !!is_on($thing) == ($to eq 'on') }) or die "`$name` did not turn $to\n"; }
  #|
  #|sub locked { must('ioreg', '-n', 'Root', '-d1', '-a') =~ m{<key>IOConsoleLocked</key>\s*<true/>} }
  #|sub vnc { local @ENV{qw(CUA_VNC_SERVER CUA_VNC_USER CUA_VNC_PASSWORD CUA_VNC_LOG)} = ('127.0.0.1', (getpwuid $<)[0], $secret, '/dev/null');
  #|  must('cua-driver', 'permissions', 'vnc', @_) }
  #|sub unlock {
  #|  return unless locked();
  #|  said('caffeinate', '-u', '-t', '2'); vnc('type-env', 'CUA_VNC_PASSWORD');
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
  #|sub inputs { $json->decode(must('osascript', '-l', 'JavaScript', '-e', $input, 'look')) }
  #|sub choose { my $to = shift; must('osascript', '-l', 'JavaScript', '-e', $input, 'select', $to);
  #|  until_so(5, sub { inputs()->{now} eq $to }) or die "the input method `$to` was not taken\n"; }
  #|
  #|# macpermit's answer; 40 is one that stopped short and says why.
  #|sub permit { my ($code, $out, $err) = said('macpermit', '--json', @_); die "`macpermit` is not there\n" if $code == 127;
  #|  my $a = eval { $json->decode($out) } // {};
  #|  if ($code) { my ($p) = grep { $_->{why} } @{ $a->{permissions} // [] };
  #|    die 'macpermit: ' . ($p ? "$p->{why}; $p->{left}" : $a->{error} // "it exited $code") . "\n" }
  #|  $a }
  #|sub holds { my $app = shift; map { ($_->{permission} => $_->{state}) } @{ permit('status', $app)->{holds} // [] } }
  #|
  #|my %reads = (
  #|  placed => sub { -e $mark ? "aside\n" : "in place\n" },
  #|  running => sub { my $app = target(splice @_, 0, 3); directory(at($_)) for @_; pids($app) ? "open\n" : "closed\n" },
  #|  net => sub { join '', map { "$_ " . (is_on($_) ? 'on' : 'off') . "\n" } @_ },
  #|  screen => sub { locked() ? "locked\n" : "unlocked\n" },
  #|  awake => sub { (locked() ? 'locked' : 'unlocked') . ', wake ' . (wake_set() ? 'set' : 'not set') . "\n" },
  #|  input => sub { inputs()->{now} . "\n" },
  #|  permits => sub { my $app = installed(splice @_, 0, 3); my %h = holds($app); join '', map { "$_ " . ($h{$_} // 'absent') . "\n" } @_ },
  #|);
  #|my %asks = (
  #|  look => sub { look(target(@_)) }, unpack => \&unpacked,
  #|  pack => sub { must('ditto', '-c', '-k', '--sequesterRsrc', '--keepParent', @_); 1 },
  #|  walks => sub { my $dir = directory("$root/new-user/$_[0]"); [ sort grep { !-l && -d } glob(quotemeta($dir) . '/*') ] },
  #|  'net-look' => sub { my @t; for (grep { $_->{on} && $_->{dev} ne '' } services()) {
  #|      if ($_->{port} eq 'Wi-Fi') { push @t, "wifi:$_->{dev}" if is_on("wifi:$_->{dev}") }
  #|      else { push @t, "service:$_->{name}" if (said('ifconfig', $_->{dev}))[1] =~ /^\s+inet (?!169\.254)/m } } \@t },
  #|  'input-look' => \&inputs, 'permit-look' => sub { +{ holds(installed(@_)) } },
  #|  'asks-after-sleep' => sub { my (undef, $o, $e) = said('sysadminctl', '-screenLock', 'status'); "$o$e" =~ /screenLock is off/i ? JSON::PP::false : JSON::PP::true },
  #|  'can-admin' => sub { admin('/usr/bin/true'); 1 },
  #|  'can-unlock' => sub { my $shot = ($ENV{TMPDIR} // '/tmp') . "/roadtest-$$.png"; my $ok = eval { vnc('shot', $shot); 1 }; my $why = $@; unlink $shot; $ok or die $why; 1 },
  #|);
  #|my %does = (
  #|  quit => sub { quit(installed(@_)) }, aside => \&aside, place => \&place,
  #|  receive => sub { make_path($kept, { mode => 0700 }); open(my $f, '>', "$kept/package.zip") or die "$kept: $!\n";
  #|    my $part; while (sysread STDIN, $part, 1 << 20) { print $f $part or die "$kept: $!\n" } close $f or die "$kept: $!\n" },
  #|  kill => sub { my @p = pids(installed(@_)) or die "the app is not running\n"; kill KILL => @p; my %old = map { $_ => 1 } @p;
  #|    until_so(10, sub { !grep { $old{$_} } pids($_[0]) }) or die "the app did not end\n" },
  #|  'net-cut' => sub { my ($seconds, @things) = @_; make_path($kept, { mode => 0700 });
  #|    apart(sub {
  #|      my $end = time + 1 + $seconds; sleep 1; my $why = '';
  #|      eval { turn($_, 'off') for @things; 1 } or $why = $@; hold("$kept/net", $why eq '' ? 'off' : "failed: $why");
  #|      sleep 1 while $why eq '' && time < $end;
  #|      for (1 .. 60) { last if eval { is_on($_) || turn($_, 'on') for @things; 1 }; sleep 2 }
  #|      hold("$kept/net", 'back') if $why eq '';
  #|    }) },
  #|  'net-said' => sub { print -e "$kept/net" ? held("$kept/net") : 'set' },
  #|  lock => sub { must('osascript', '-l', 'JavaScript', '-e', q{ObjC.import('Foundation'); $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/login.framework').load; ObjC.bindFunction('SACLockScreenImmediate', ['int', []]); $.SACLockScreenImmediate()});
  #|    until_so(10, \&locked) or die "macOS did not lock the screen\n" },
  #|  sleep => sub { my $seconds = shift; make_path($kept, { mode => 0700 });
  #|    my $when = POSIX::strftime('%m/%d/%y %H:%M:%S', localtime(time + $seconds));
  #|    hold("$kept/wake", $when); hold("$kept/slept", sleeptime());
  #|    admin('pmset', 'schedule', 'wake', $when, $id); wake_set() or die "macOS did not take the time to wake at\n";
  #|    apart(sub { sleep 1; said('pmset', 'sleepnow') }) },
  #|  slept => sub { print sleeptime() > held("$kept/slept") && !wake_set() ? 'yes' : 'no' },
  #|  'input-other' => \&choose,
  #|  'permit-off' => sub { my $app = installed(splice @_, 0, 3); my @p = @_; permit('off', $app, map { "--$_" } map { tr/_/-/r } @p);
  #|    my %h = holds($app); /^(off|absent)$/ or die "a permission is still on\n" for map { $h{$_} // 'absent' } @p },
  #|);
  #|my %backs = (
  #|  back => \&back,
  #|  open => sub { my $app = installed(@_); return if pids($app); must('open', '-g', $app); until_so(15, sub { scalar pids($app) }) or die "the app did not open\n" },
  #|  'net-back' => sub { stop_apart(); is_on($_) || turn($_, 'on') for @_ },
  #|  unlock => \&unlock,
  #|  'sleep-back' => sub { stop_apart(); admin('pmset', 'schedule', 'cancel', 'wake', held("$kept/wake"), $id) if -e "$kept/wake" && wake_set(); unlock() if $_[0] eq 'unlocked' },
  #|  'input-back' => \&choose,
  #|  'permit-on' => sub { my $app = installed(splice @_, 0, 3); permit('on', $app, map { "--$_" } map { tr/_/-/r } @_) },
  #|  # Only once all is back; a change that comes to it later finds the door shut.
  #|  clean => sub { -e $mark and die "it is still aside\n"; stop_apart(); gone($kept); unlink "$mark.new"; make_path(dirname($ended), { mode => 0700 }); hold($ended, '');
  #|    for (glob(quotemeta(dirname($ended)) . '/*')) { unlink $_ if -M $_ > 7 } },
  #|);
  #|
  #|eval {
  #|  defined $home && $home =~ m{^/.+} && -d $home && Cwd::realpath($home) ne '/' or die "no home directory\n";
  #|  if ($verb =~ s/^secret://) { $secret = <STDIN> // ''; chomp $secret }
  #|  if (my $ask = $asks{$verb}) { print $json->encode($ask->(@args)); return 1 }
  #|  $id = shift @args; ($kept, $mark, $ended) = map { "$root/$_/$id" } qw(kept aside ended);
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
/// The arguments that run `verb` of [hand], `rest` its own.
fn by_hand(verb : String, rest : Array[String]) -> Array[String] {
  ["/usr/bin/perl", "-e", hand, "--", verb, ..rest]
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
  let verb = if secret is Some(_) { "secret:\{verb}" } else { verb }
  let ran = self.run(device, by_hand(verb, rest), limit~, secret?, file?)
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
  limit~ : Int32 = 60,
) -> Json {
  @json.parse(self.by_hand(device, verb, rest, what~, limit~))
}

///|
/// The name of one change: its own on every device, and nobody's.
fn new_id() -> String {
  "roadtest-\{@async.now()}"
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
    back: by_hand(
      if password {
        "secret:\{back.0}"
      } else {
        back.0
      },
      [id, ..back.1],
    ),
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
  agreed~ : Bool,
) -> Unit {
  let id = new_id()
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
    back=("open", which),
    left=true,
  )
  self.change(device, act, change, agreed~, () => {
    self.by_hand(device, "quit", [id, ..which], what="closing the app")
    |> ignore
  })
}

///|
/// The commands that put back what a write left changed on `device`.
fn put_back_by(device : @device.Device) -> FixedArray[String] {
  ["\{@core.binary} undo all --device \{device.name}"]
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
