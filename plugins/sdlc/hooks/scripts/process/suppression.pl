use strict;
use warnings;
use JSON::PP;

my $comment = qr{(?://|/\*|<!--)\s*};
my $test_file = qr{(?:^|/)(?:tests?|__tests__|e2e|cypress|spec|specs)/|\.(?:test|spec|cy|e2e)\.[^/]+$|_(?:test|spec)\.[^/]+$|(?:^|/)test_[^/]*\.py$};
my $generated = qr{(?:^|/)(?:node_modules|vendor|dist|build|gen|generated|__generated__)/|\.(?:gen|generated)\.[^/]+$};

my @rules = (
  [ qr{\.(?:[cm]?[jt]sx?|vue|svelte|astro)$}, 'any', 'eslint-disable', qr{${comment}eslint-disable} ],
  [ qr{\.(?:[cm]?[jt]sx?|vue|svelte|astro)$}, 'any', 'biome-ignore', qr{${comment}biome-ignore} ],
  [ qr{\.(?:[cm]?tsx?|vue|svelte|astro)$}, 'any', '@ts-ignore or @ts-nocheck', qr{${comment}\@ts-(?:ignore|nocheck)} ],
  [ qr{\.(?:[cm]?tsx?|vue|svelte|astro)$}, 'source', '@ts-expect-error', qr{${comment}\@ts-expect-error} ],
  [ qr{\.(?:[cm]?[jt]sx?)$}, 'test', 'a skipped or focused test', qr{(?<![.\w'"\x60])(?:it|test|describe)(?:\.\w+)*\.(?:skip|only|fixme|skipIf|todo)\b|(?<![.\w'"\x60])x(?:it|describe|test)\s*\(} ],
  [ qr{\.py$}, 'any', 'noqa, type: ignore, or pylint: disable', qr{#\s*(?:(?:ruff|flake8):\s*)?(?:noqa\b|type:\s*ignore|pylint:\s*disable|pyright:\s*ignore|nosec\b)}i ],
  [ qr{\.py$}, 'any', 'a skipped test', qr{\@(?:pytest\.mark\.(?:skip|xfail)|unittest\.skip\w*)\b} ],
  [ qr{\.go$}, 'any', 'nolint', qr{//\s*nolint} ],
  [ qr{\.go$}, 'test', 'a skipped test', qr{\bt\.Skip(?:f|Now)?\(} ],
  [ qr{\.rs$}, 'any', 'allow or ignore', qr{#!?\[\s*(?:allow\(|ignore\b)} ],
  [ qr{\.(?:java|kt)$}, 'any', 'a suppressed warning or a disabled test', qr{\@(?:SuppressWarnings|Suppress|Disabled|Ignore)\b} ],
  [ qr{\.rb$}, 'any', 'rubocop:disable', qr{#\s*rubocop:\s*disable} ],
  [ qr{\.(?:sh|bash)$}, 'any', 'shellcheck disable', qr{#\s*shellcheck\s+disable} ],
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
  my (undef, $base, $top) = @ARGV;
  open my $list, '-|', 'git', '-C', $top, '-c', 'core.quotepath=false', 'diff', '--name-status', '--diff-filter=AMR', '-M', "$base...HEAD" or exit 0;
  my @changes = <$list>;
  close $list;
  exit 0 unless @changes;
  open my $ancestor, '-|', 'git', '-C', $top, 'merge-base', $base, 'HEAD' or exit 0;
  chomp(my $from = <$ancestor> // '');
  close $ancestor;
  exit 0 unless $from;
  my @found;
  for my $line (@changes) {
    chomp $line;
    my ($status, @paths) = split /\t/, $line;
    my ($old_path, $path) = ($paths[0], $paths[-1]);
    my $old = $status =~ /^A/ ? '' : git_show($top, "$from:$old_path");
    my @names = added($path, $old, git_show($top, "HEAD:$path"), 1);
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
$path = ($data->{cwd} // '.') . "/$path" unless $path =~ m{^(?:/|[A-Za-z]:)};
$path =~ s{/\.(?=/)}{}g;
1 while $path =~ s{/(?!\.\.(?:/|$))[^/]+/\.\.(?=/|$)}{};

if (($ENV{SDLC_HOOK_SCOPE} // 'all') eq 'repo') {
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
if (ref($tool->{edits}) eq 'ARRAY') {
  $old = join "\n", map { $_->{old_string} // '' } @{ $tool->{edits} };
  $new = join "\n", map { $_->{new_string} // '' } @{ $tool->{edits} };
} elsif (defined $tool->{new_string}) {
  ($old, $new) = ($tool->{old_string} // '', $tool->{new_string});
} else {
  $new = $tool->{content} // $tool->{new_source} // '';
  if (defined $tool->{content} && open my $existing, '<:encoding(UTF-8)', $path) {
    $old = <$existing> // '';
  }
}

my $rel = $path;
my $cwd = $data->{cwd} // '';
$rel =~ s{^\Q$cwd\E/+}{} if length $cwd;
my $disk = '';
(my $dir = $path) =~ s{/[^/]*$}{};
if (-f $path && open my $tracked, '-|', 'git', '-C', $dir, 'ls-files', '--error-unmatch', '--', $path) {
  my $listed = <$tracked> // '';
  close $tracked;
  if ($? == 0 && length $listed && open my $file, '<:encoding(UTF-8)', $path) {
    $disk = <$file> // '';
    close $file;
  }
}
my @names = added($rel, $old, $new, 1, $disk);
exit 0 unless @names;
binmode STDERR, ':encoding(UTF-8)';
print STDERR "The sdlc plugin hook blocked this write.\n",
  "Problem: It adds ", join(', ', @names), " to $path.\n",
  "Fix: Fix the code that the tool reports, and keep every test running.\n",
  "Retry: When the finding is wrong, stop and ask the person to add it.\n";
exit 2;
