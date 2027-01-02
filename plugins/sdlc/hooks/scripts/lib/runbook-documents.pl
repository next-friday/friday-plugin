use strict;
use warnings;

local $/;
my $text = <STDIN>;
my $whole = $text;
my $doc = qr{(?:[^\s"'\\;&|()<>]*/)?runbooks/[\w./-]+\.md}i;
my $shell = qr{(?<![\w.-])(?:(?:ba|da|z|k|fi)?sh|source|eval|xargs)(?![\w.-])|(?:^|[|;&\n])\s*\.\s};
my $script = qr{(?<![\w.-])(?:python[\d.]*|node|deno|bun|perl|ruby|php)(?![\w.-])};
my $launch = qr{\b(?:subprocess|child_process|importlib|import_module|runpy|pty|pexpect|getattr)\b|\b\w*(?:exec|spawn|popen|system|eval)\w*\s*\(|\bimport\b[^\n]*\b(?:system|exec|spawn|popen)|`}i;
my $prefix = qr{(?:env|sudo|exec|command|nohup|time|timeout|nice|coproc|then|do|else|elif|if|while|until|for|!|\{)(?=\s)};
my $start = qr/(?:^|[|(){])\s*/;

my @bodies;
$text =~ s{^([^\n]*?)(<<-?[ \t]*(["']?)(\w+)\3)([^\n]*)\n(.*?\n)??([ \t]*\4[ \t]*)(?=\n|\z)}{
  my ($head, $mark, $quote, $rest, $body, $end) = ($1, $2, $3, $5, $6 // '', $7);
  my $line = "$head $rest";
  my $after = substr($whole, $+[0] > length($whole) ? length($whole) : $+[0]);
  my $safe = $line !~ $shell && ($quote ne '' || $body !~ m{\$\(|`});
  $safe &&= $line =~ $script ? $body !~ $launch : $after !~ m{$shell|$script|\bchmod\b};
  $body =~ s{$doc}{DOCUMENT}g if $safe;
  push @bodies, "\n$body$end";
  "$head<<\x01$#bodies\x01$rest";
}gmse;

my $quoted = qr{"(?:\\.|[^"\\])*"|'[^']*'}s;
my $nested = $text =~ m{\$\(|`|<\(|[\)\}]\s*\||\b(?:done|fi|esac)\s*\|} && $text =~ m{$shell|$script};

$text =~ s{((?:$quoted|\\.|[<>]&|&>|[^;&\n"'\\])+)}{
  my $step = $1;
  my $plain = $step =~ s{((?:$quoted|\\.|[^\s"'\\<>|()])+)}{
    my $word = $1;
    (my $bare = $word) =~ tr/"'\\//d;
    $bare =~ m{\A(?:$doc|\./[\w./-]+\.md)\z}i ? "\x02" : $word;
  }gesr;
  my $runs = $plain =~ $shell
    || $plain =~ m{$start(?:\w+=\S*\s+)*\x02}
    || $plain =~ m{$start${prefix}[^|]*\x02}
    || $plain =~ m{<\s*\x02}
    || $plain =~ m{$script(?:\s+-\S*)*\s+\x02}
    || $plain =~ m{\|[^|]*$script}
    || $plain =~ m{(?:$script|awk\b).*$launch}s;
  $runs ||= $plain =~ m{\bsed\b.*(?<!\w)s([^\w\s\\])(?:\\.|(?!\1).)*\1(?:\\.|(?!\1).)*\1\w*e}s
    || $plain =~ m{\bsed\b.*['"\d/\x24;\x7b]\s*e[\s'"]}s;
  $runs ? $step : $plain =~ s{\x02}{DOCUMENT}gr;
}gesx unless $nested;

$text =~ s{\x01(\d+)\x01([^\n]*)}{$2$bodies[$1]}g;
print $text;
