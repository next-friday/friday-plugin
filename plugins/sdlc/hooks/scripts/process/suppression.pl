use strict;
use warnings;
use JSON::PP;

my $test_file = qr{(?:^|/)(?:tests?|__tests__|e2e|cypress|spec|specs)/|\.(?:test|spec|cy|e2e)\.[^/]+$|_(?:test|spec)\.[^/]+$|(?:^|/)test_[^/]*\.py$};
my $generated = qr{(?:^|/)(?:node_modules|vendor|dist|build|gen|generated|__generated__)/|\.(?:gen|generated)\.[^/]+$};

my @rules = (
  [ qr{\.(?:[cm]?[jt]sx?)$}, 'test', 'a skipped or focused test', qr{(?<![.\w'"\x60])(?:it|test|describe)(?:\.\w+)*\.(?:skip|only|fixme|skipIf)\b|(?<![.\w'"\x60])x(?:it|describe|test)\s*\(} ],
  [ qr{\.py$}, 'any', 'a skipped test', qr{\@(?:pytest\.mark\.(?:skip|xfail)|unittest\.skip\w*)\b} ],
  [ qr{\.go$}, 'test', 'a skipped test', qr{\bt\.Skip(?:f|Now)?\(} ],
  [ qr{\.rs$}, 'any', 'an ignored test', qr{#!?\[\s*ignore\b} ],
  [ qr{\.(?:java|kt)$}, 'any', 'a disabled test', qr{\@(?:Disabled|Ignore)\b} ],
);

sub added {
  my ($path, $old, $new, $tool_write, $disk) = @_;
  $path = lc $path;
  my $header = join "\n", grep { defined } (split /\n/, defined $disk ? $disk : length $old ? $old : ($tool_write ? '' : $new))[0 .. 4];
  return () if $path =~ $generated || $header =~ /\@generated\b/;
  my $kind = $path =~ $test_file ? 'test' : 'source';
  my @names;
  for my $rule (@rules) {
    my ($files, $where, $name, $pattern) = @$rule;
    next unless $path =~ $files && ($where eq 'any' || $where eq $kind);
    my $before = () = $old =~ /$pattern/g;
    my $after = () = $new =~ /$pattern/g;
    push @names, $name if $after > $before;
  }
  return @names;
}

sub git_show {
  my ($top, $spec) = @_;
  open my $handle, '-|', 'git', '-C', $top, 'show', $spec or return '';
  local $/;
  my $text = <$handle>;
  close $handle;
  return defined $text ? $text : '';
}

if (@ARGV && $ARGV[0] eq '--diff') {
  my (undef, $base, $top, $rev) = @ARGV;
  $rev //= 'HEAD';
  open my $list, '-|', 'git', '-C', $top, '-c', 'core.quotepath=false', 'diff', '--name-status', '--diff-filter=AMR', '-M', "$base...$rev" or exit 0;
  my @changes = <$list>;
  close $list or exit 3;
  exit 0 unless @changes;
  open my $ancestor, '-|', 'git', '-C', $top, 'merge-base', $base, $rev or exit 0;
  chomp(my $from = <$ancestor> // '');
  close $ancestor;
  exit 0 unless $from;
  my @found;
  for my $line (@changes) {
    chomp $line;
    my ($status, @paths) = split /\t/, $line;
    my ($old_path, $path) = ($paths[0], $paths[-1]);
    my $old = $status =~ /^A/ ? '' : git_show($top, "$from:$old_path");
    my @names = added($path, $old, git_show($top, "$rev:$path"), $status =~ /^A/ ? 0 : 1, undef);
    push @found, "$path (" . join(', ', @names) . ")" if @names;
  }
  print join(', ', @found), "\n" if @found;
  exit(@found ? 1 : 0);
}

local $/;
my $input = <STDIN>;
my $data = eval { JSON::PP->new->utf8->decode($input // '') };
exit 0 unless length($input // '');
if (ref($data) ne 'HASH') {
  print STDERR "The sdlc plugin hook blocked this edit.\nProblem: The hook input is not valid JSON.\nFix: Run the edit again.\n";
  exit 2;
}
exit 0 unless ref($data->{tool_input}) eq 'HASH';
my $tool = $data->{tool_input};
my $path = $tool->{file_path} // $tool->{notebook_path} // $tool->{target_notebook} // '';
exit 0 unless length $path;
$path =~ s{\\}{/}g;
$data->{cwd} =~ s{\\}{/}g if defined $data->{cwd};
$path = ($data->{cwd} // '.') . "/$path" unless $path =~ m{^(?:/|[A-Za-z]:)};
$path =~ s{/\.(?=/)}{}g;
1 while $path =~ s{/(?!\.\.(?:/|$))[^/]+/\.\.(?=/|$)}{};

if (($ENV{SDLC_HOOK_SCOPE} // 'repo') eq 'repo') {
  my $dir = $path;
  my $onboarded = 0;
  while ($dir =~ s{/[^/]*$}{} && length $dir) {
    next unless -e "$dir/.git";
    $onboarded = -f "$dir/sdlc.yml" || -d "$dir/intent" || -d "$dir/incidents" || -f "$dir/.claude/protected-paths";
    last;
  }
  exit 0 unless $onboarded;
}

my ($old, $new) = ('', '');
my @edits = ref($tool->{edits}) eq 'ARRAY' ? @{ $tool->{edits} } : defined $tool->{new_string} ? ($tool) : ();
if (@edits) {
  $old = join "\n", map { $_->{old_string} // '' } @edits;
  $new = join "\n", map { $_->{new_string} // '' } @edits;
  if (open my $existing, '<:encoding(UTF-8)', $path) {
    my $orig = <$existing> // '';
    my $cur = $orig;
    my $applied = 1;
    for my $edit (@edits) {
      my ($from, $to) = ($edit->{old_string} // '', $edit->{new_string} // '');
      my $at = length $from ? index($cur, $from) : -1;
      if ($at < 0) { $applied = 0; last }
      if ($edit->{replace_all}) {
        my $out = '';
        while ((my $hit = index($cur, $from)) >= 0) { $out .= substr($cur, 0, $hit) . $to; $cur = substr($cur, $hit + length $from) }
        $cur = $out . $cur;
      } else {
        substr($cur, $at, length $from) = $to;
      }
    }
    ($old, $new) = ($orig, $cur) if $applied;
  }
} else {
  $new = $tool->{content} // $tool->{new_source} // '';
  if (defined $tool->{content} && open my $existing, '<:encoding(UTF-8)', $path) {
    $old = <$existing> // '';
  }
}

my $rel = $path;
my $cwd = $data->{cwd} // '';
$rel =~ s{^\Q$cwd\E/+}{} if length $cwd;
(my $dir = $path) =~ s{/[^/]*$}{};
(my $base = $path) =~ s{^.*/}{};
open my $stderr, '>&', \*STDERR;
open STDERR, '>', '/dev/null';
my $disk = -d $dir ? git_show($dir, "HEAD:./$base") : '';
open STDERR, '>&', $stderr;
my @names = added($rel, $old, $new, 1, $disk);
exit 0 unless @names;
binmode STDERR, ':encoding(UTF-8)';
print STDERR "The sdlc plugin hook blocked this write.\n",
  "Problem: It adds ", join(', ', @names), " to $path.\n",
  "Fix: Keep every test running. Fix the code until the test passes, and never skip or delete a failing test.\n",
  "Retry: When the test itself is wrong, stop and show this message to the engineer.\n";
exit 2;
