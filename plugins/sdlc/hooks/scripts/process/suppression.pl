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

my $slash_files = qr{\.(?:[cm]?[jt]sx?|vue|svelte|astro|go|rs|java|kt|kts|c|h|cc|cpp|hpp|cs|swift|scala|dart|php)$};
my $hash_files = qr{\.(?:py|sh|bash|zsh|rb|pl|pm|r)$};
my $eslint_files = qr{\.(?:[cm]?[jt]sx?|vue|svelte|astro)$};
my $markup_files = qr{\.(?:vue|svelte|astro)$};

sub comments {
  my ($text, $hash, $markup, $shell, $python, $rust, $js) = @_;
  my @found;
  pos($text) = 0;
  my $len = length $text;
  while (pos($text) < $len) {
    my $start = pos($text);
    my $body;
    if (!$hash && $text =~ m{\G(//[^\n]*|/\*.*?(?:\*/|\z))}gcs) { $body = $1 }
    elsif ($markup && $text =~ m{\G(<!--.*?(?:-->|\z))}gcs) { $body = $1 }
    elsif ($hash && $text =~ m{\G#}gc) {
      my $before = $start ? substr($text, $start - 1, 1) : "\n";
      next if $shell && $before !~ /[\s;&|]/;
      $text =~ m{\G([^\n]*)}gc;
      next if $start == 0 && substr($1, 0, 1) eq '!';
      $body = "#$1";
    }
    elsif ($hash && $text =~ m{\G("""|''')}gc) {
      my $quote = $1;
      $text =~ m{\G.*?(?:\Q$quote\E|\z)}gcs;
      next;
    }
    elsif ($hash && !$python && ($shell ? $text =~ m{\G<<[-~]?[ \t]*(['"]?)([A-Za-z_]\w*)\1}gc : $text =~ m{\G<<[-~]?(['"]?)([A-Z_][A-Z0-9_]*)\1(?!\w)}gc)) {
      my $tag = $2;
      my $after = pos($text);
      $text =~ m{\G.*?\n[ \t]*\Q$tag\E[ \t]*(?:\n|\z)}gcs or pos($text) = $after;
      next;
    }
    elsif ($text =~ m{\G\\.}gcs) { next }
    elsif ($rust && $text =~ m{\G'(?:[^'\\\n]|\\[^\n]{1,10}?)'}gc) { next }
    elsif ($rust && $text =~ m{\G'[A-Za-z_]\w*}gc) { next }
    elsif ($js && substr($text, $start > 200 ? $start - 200 : 0, $start > 200 ? 200 : $start) =~ /(?:^|[(,=:\[!&|?{};])\s*\z/ && $text =~ m{\G/(?![/*])(?:[^/\\\n\[]|\\.|\[(?:[^\]\\\n]|\\.)*\])+/[A-Za-z]*}gc) { next }
    elsif (!$hash && $text =~ m{\G"(?:[^"\\\n]|\\.)*(?:"|(?=\n)|\z)}gcs) { next }
    elsif ($hash && $text =~ m{\G"(?:[^"\\]|\\.)*(?:"|\z)}gcs) { next }
    elsif ($hash && $text =~ m{\G'(?:[^'\\]|\\.)*(?:'|\z)}gcs) { next }
    elsif ($text =~ m{\G'(?:[^'\\\n]|\\.)*'}gcs) { next }
    elsif (!$hash && $text =~ m{\G`(?:[^`\\]|\\.)*(?:`|\z)}gcs) { next }
    elsif ($text =~ m{\G[^/#"'`<\\]+}gc) { next }
    else { $text =~ m{\G.}gcs; next }
    my $end = pos($text);
    my ($prev) = substr($text, 0, $start) =~ /(\S)\s*\z/;
    my ($next) = substr($text, $end) =~ /\A\s*(\S)/;
    push @found, { body => $body, prev => $prev // '', next => $next // '' };
  }
  return @found;
}

sub eslint_config {
  my ($top) = @_;
  return '' unless defined $top && length $top;
  my $text = '';
  for my $name (qw(eslint.config.js eslint.config.mjs eslint.config.cjs eslint.config.ts eslint.config.mts eslint.config.cts .eslintrc .eslintrc.js .eslintrc.cjs .eslintrc.json .eslintrc.yaml .eslintrc.yml package.json)) {
    open my $file, '<', "$top/$name" or next;
    local $/;
    $text .= <$file> // '';
    close $file;
  }
  return $text;
}

sub new_comments {
  my ($path, $old, $new, $config) = @_;
  my $hash = $path =~ $hash_files;
  return () unless $hash || $path =~ $slash_files;
  my $markup = $path =~ $markup_files;
  my $shell = $path =~ m{\.(?:sh|bash|zsh)$};
  my $python = $path =~ m{\.py$};
  my $rust = $path =~ m{\.rs$};
  my $js = $path =~ m{\.(?:[cm]?[jt]sx?)$};
  my $eslint = $path =~ $eslint_files;
  my $jsdoc = $config =~ m{require-jsdoc['"]?\s*[:,]\s*\[?\s*(?!['"]?off\b|0\b)} || $config =~ m{plugin:jsdoc/|jsdoc\.configs\b|jsdoc[^\n]{0,40}recommended};
  my $header = $config =~ m{header/header|headers/header-format|notice/notice|license-header/};
  my %seen;
  $seen{ join ' ', split ' ', $_->{body} }++ for comments($old, $hash, $markup, $shell, $python, $rust, $js);
  my @found;
  for my $note (comments($new, $hash, $markup, $shell, $python, $rust, $js)) {
    my $key = join ' ', split ' ', $note->{body};
    if ($seen{$key}) { $seen{$key}--; next }
    my $inner = $note->{body};
    $inner =~ s{\A(?://|/\*+|<!--|#)\s*}{};
    $inner =~ s{\s*(?:\*/|-->)\z}{};
    next if $path =~ /\.go$/ && $note->{body} =~ m{\A//go:};
    if ($eslint) {
      next if $inner =~ /falls?\s?through/i;
      next if $inner =~ /\Ano default\z/i;
      next if $note->{prev} eq '{' && $note->{next} eq '}';
      next if $inner =~ /\A(?:eslint-|eslint\s|globals?\s|exported\s|\@ts-)/;
      next if $jsdoc && $note->{body} =~ m{\A/\*\*};
      next if $header && $note->{prev} eq '';
    }
    push @found, $note->{body};
  }
  return @found;
}

sub added {
  my ($path, $old, $new, $tool_write, $disk, $config) = @_;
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
  my @notes = new_comments($path, $old, $new, $config // '');
  if (@notes) {
    (my $first = $notes[0]) =~ s/\s+/ /g;
    push @names, 'a code comment (' . substr($first, 0, 80) . ')';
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
  close $list or exit 3;
  exit 0 unless @changes;
  open my $ancestor, '-|', 'git', '-C', $top, 'merge-base', $base, 'HEAD' or exit 0;
  chomp(my $from = <$ancestor> // '');
  close $ancestor;
  exit 0 unless $from;
  my @found;
  my $config = eslint_config($top);
  for my $line (@changes) {
    chomp $line;
    my ($status, @paths) = split /\t/, $line;
    my ($old_path, $path) = ($paths[0], $paths[-1]);
    my $old = $status =~ /^A/ ? '' : git_show($top, "$from:$old_path");
    my @names = added($path, $old, git_show($top, "HEAD:$path"), $status =~ /^A/ ? 0 : 1, undef, $config);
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
my $top = '';
if (-d $dir && open my $root, '-|', 'git', '-C', $dir, 'rev-parse', '--show-toplevel') {
  ($top = <$root> // '') =~ s{\s+\z}{};
  close $root;
}
open STDERR, '>&', $stderr;
my @names = added($rel, $old, $new, 1, $disk, eslint_config($top));
exit 0 unless @names;
binmode STDERR, ':encoding(UTF-8)';
print STDERR "The sdlc plugin hook blocked this write.\n",
  "Problem: It adds ", join(', ', @names), " to $path.\n",
  "Fix: Fix the code that the tool reports, and keep every test running. Remove each code comment. A comment passes only when ESLint requires it: a falls through comment, a no default comment, a comment alone in an empty block, a JSDoc block when the ESLint config turns on jsdoc/require-jsdoc, and a file header when an ESLint header rule is on.\n",
  "Retry: When the finding is wrong, stop and ask the person to add it.\n";
exit 2;
