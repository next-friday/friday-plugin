use strict;
use warnings;

local $/;
my $text = <STDIN>;
my $whole = $text;
my $doc = qr{(?:[^\s"'\\;&|()<>]*/)?runbooks/(?!\S*\.\.)[\w./-]+\.md}i;
my $shell = qr{(?<![\w.-])(?:(?:ba|da|z|k|fi)?sh|source|eval|xargs)(?![\w.-])|(?:^|[|;&\n])\s*\.\s};
my $script = qr{(?<![\w.-])(?:python[\d.]*|node|deno|bun|perl|ruby|php)(?![\w.-])};
my $launch = qr{\b(?:subprocess|child_process|importlib|import_module|runpy|pty|pexpect|getattr|globals|vars|ctypes|plumbum|paramiko|fabric|__\w+__)\b|\b\w*(?:exec|spawn|popen|system|eval)\w*\s*\(|\bimport\b[^\n]*\b(?:system|exec|spawn|popen)|\.\w*(?:exec|spawn|popen|system)|["'](?:exec|spawn|popen|system)\w*["']|`}i;
my $keyword = qr{\A(?:then|do|else|elif|if|while|until|!|\{|\w+=.*)\z}s;
my $runner = qr{\A(?:npx|bunx|npm|pnpm|yarn)\z};
my $subcommand = qr{\A(?:exec|dlx|run|x|--|-y|--yes)\z};
my $launcher = qr{\A(?:env|sudo|exec|command|nohup|time|timeout|nice|coproc)\z};

my @docs;

sub edits {
  my ($command, @words) = @_;
  shift @words while @words && $words[0] =~ $keyword;
  my $tool = shift(@words) // return 0;
  $tool =~ s{.*/}{};
  return 1 if $tool eq 'tee';
  if ($tool =~ m{\A(?:cp|mv)\z}) {
    return 0 if grep { m{\A(?:-\w*t|--target)} } @words;
    my ($target) = ($words[-1] // '') =~ m{\A\x02(\d+)\x02\z} or return 0;
    return $docs[$target] =~ $doc || !grep { m{\A\x02(\d+)} && $docs[$1] =~ $doc } @words;
  }
  if ($tool eq 'sed') {
    return 0 unless grep { m{\A(?:-[nErsuz]*i|--in-place=?)[.\w'\x22]*\z} } @words;
    return 0 if grep { m{\A(?:-[nErsuz]*f|--file)} } @words;
    return 0 if $command =~ m{(?<!\w)s([^\w\s\\])(?:\\.|(?!\1).)*\1(?:\\.|(?!\1).)*\1\w*[ew]}s;
    return $command !~ m{[\s'"\d/\x24;\x7b\x7d!,I]\s*[ewW](?:[\s'";\x7d]|\z)|['"\d\x24;\x7b\x7d!]\s*[wW]/}s;
  }
  if ($tool eq 'perl') {
    my $in_place = 0;
    while (@words && $words[0] =~ m{\A-(?:0\d*|p|p?i[.\w]*)\z}) {
      $in_place = 1 if shift(@words) =~ m{\A-p?i};
    }
    return 0 unless $in_place && @words > 1 && $words[0] =~ m{\A-p?e\z};
    return $words[1] =~ m{\As([/|#,])(?:\\.|(?!\1)[^\\\x40\x24\x60\x7b])*\1(?:\\.|(?!\1)[^\\\x40\x24\x60\x7b])*\1[gimsx]*\z}s;
  }
  if ($tool =~ $runner) {
    shift @words while @words && $words[0] =~ $subcommand;
    $tool = shift(@words) // return 0;
  }
  return 0 if $tool =~ m{\A-|\x02} || $tool =~ $launcher || $tool =~ $runner || $tool =~ $subcommand || $tool =~ $script;
  my $flag = 0;
  for my $word (@words) {
    return 0 if $word =~ m{\x02} && !$flag;
    $flag = $word =~ m{\A--(?:write|fix)\z} if $word =~ m{\A-};
  }
  return $flag;
}

my @bodies;
$text =~ s{^([^\n]*?)(<<-?[ \t]*(["']?)(\w+)\3)([^\n]*)\n(.*?\n)??([ \t]*\4[ \t]*)(?=\n|\z)}{
  my ($head, $mark, $quote, $rest, $body, $end) = ($1, $2, $3, $5, $6 // '', $7);
  my $line = "$head $rest";
  my $after = substr($whole, $+[0] > length($whole) ? length($whole) : $+[0]);
  my $safe = $line !~ $shell && ($quote ne '' || $body !~ m{\$\(|`});
  $safe &&= $head =~ m{(?:\A|[;&|(])\s*(?:python[\d.]*(?:\s+-)?\s*|(?:git|gh|cat|tee)\b[^;&|]*)\z};
  $safe &&= $rest !~ m{\|\s*+(?!(?:head|tail|grep)\b)};
  $safe &&= $line !~ m{\btee\b} || $line =~ m{\btee\b[^;&|]*\.md\b};
  $safe &&= $after !~ m{$shell|$script|\bchmod\b} && ($line !~ $script || $body !~ $launch);
  $body =~ s{$doc}{DOCUMENT}g if $safe;
  push @bodies, "\n$body$end";
  "$head<<\x01$#bodies\x01$rest";
}gmse;

my $quoted = qr{"(?:\\.|[^"\\])*"|'[^']*'}s;
my $word = qr{(?:$quoted|\\.|[^\s"'\\<>|()])+}s;
my $nested = $text =~ m{\$\(|`|<\(|[\)\}]\s*\||\b(?:done|fi|esac)\s*\|} && $text =~ m{$shell|$script};

$text =~ s{((?:$quoted|\\.|[<>]&|&>|[^;&\n"'\\])+)}{
  my $step = $1;
  my $plain = $step =~ s{($word)}{
    my $part = $1;
    (my $bare = $part) =~ tr/"'\\//d;
    $bare =~ m{\A(?:$doc|\./[\w./-]+\.md)\z}i ? do { push @docs, $part; "\x02$#docs\x02" } : $part;
  }gesr;
  if ($plain !~ $shell) {
    $plain =~ s{>\s*\x02\d+\x02}{> DOCUMENT}g;
    $plain =~ s{((?:$quoted|\\.|[^|()"'\\])+)}{
      my $command = $1;
      my @words = map { s{\A(["'])(.*)\1\z}{$2}sr } $command =~ m{($word)}g;
      edits($command, @words) ? $command =~ s{\x02\d+\x02}{DOCUMENT}gr : $command;
    }ges;
  }
  $plain =~ s{\x02(\d+)\x02}{$docs[$1]}g;
  $plain;
}gesx unless $nested;

$text =~ s{\x01(\d+)\x01([^\n]*)}{$2$bodies[$1]}g;
print $text;
