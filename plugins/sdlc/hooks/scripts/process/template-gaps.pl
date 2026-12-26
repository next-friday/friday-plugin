use strict;
use warnings;

my ($template_path, $body_path) = @ARGV;
my $issue = qr{(?:[\w.-]+/[\w.-]+)?#\d+|https?://[^\s/]+/[^\s/]+/[^\s/]+/issues/\d+};
my $loose = qr/\b(?:part of|refs?|references|related to|issues?)\b:?\s+$issue/i;
my $closing = qr/\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?)\b:?\s+/i;

sub slurp {
  my ($path) = @_;
  open my $handle, '<', $path or return '';
  local $/;
  my $text = <$handle>;
  return defined $text ? $text : '';
}

sub sections {
  my ($text, $keeps_comments) = @_;
  $text =~ s/\r//g;
  $text =~ s/\A---\n.*?\n---[ \t]*(\n|\z)//s;
  $text =~ s/<!--.*?-->//sg unless $keeps_comments;
  my @lines = split /\n/, $text;
  my @headings;
  my $fenced = '';
  for my $index (0 .. $#lines) {
    if ($lines[$index] =~ /^ {0,3}(`{3,}|~{3,})(.*)$/) {
      my ($mark, $rest) = ($1, $2);
      if ($fenced eq '' && !($mark =~ /^`/ && $rest =~ /`/)) { $fenced = $mark; next; }
      if ($fenced ne '' && substr($mark, 0, 1) eq substr($fenced, 0, 1) && length $mark >= length $fenced && $rest =~ /^\s*$/) { $fenced = ''; next; }
    }
    next if $fenced ne '';
    if ($lines[$index] =~ /^(#{1,6})\s+(.*?)\s*#*\s*$/) {
      push @headings, { level => length $1, name => $2, start => $index };
    }
  }
  for my $position (0 .. $#headings) {
    my $end = $#lines;
    for my $next (@headings[$position + 1 .. $#headings]) {
      if ($next->{level} <= $headings[$position]{level}) { $end = $next->{start} - 1; last; }
    }
    my @content = grep { length } map { (my $line = $_) =~ s/^\s+|\s+$//g; $line } @lines[$headings[$position]{start} + 1 .. $end];
    $headings[$position]{content} = join "\n", @content;
  }
  return @headings;
}

sub required_fields {
  my ($text) = @_;
  $text =~ s/\r//g;
  my @fields;
  my ($indent) = $text =~ /^([ \t]*)-\s+(?:type|id|attributes|validations):/m;
  return @fields unless defined $indent;
  for my $item (split /^\Q$indent\E-\s+/m, $text) {
    next if $item =~ /^\s*type:\s*["']?markdown\b/m;
    next unless $item =~ /^\s*required:\s*true\b/m;
    next unless $item =~ /^\s*label:\s*(.*?)\s*$/m;
    my $label = $1;
    $label =~ s/^(["'])(.*)\1$/$2/;
    push @fields, { name => $label, content => '' } if length $label;
  }
  return @fields;
}

my $template = slurp($template_path);
my @wanted = $template_path =~ /\.ya?ml$/i ? required_fields($template) : sections($template);
exit 3 unless @wanted;

my %closes = map { $_->{name} => 1 } grep { $_->{content} =~ /$closing\(?#/ } sections($template, 1);

my %written;
for my $section (sections(slurp($body_path))) {
  $written{ $section->{name} } = $section->{content} unless length($written{ $section->{name} } // '');
}

my @gaps;
for my $section (@wanted) {
  my $name = $section->{name};
  if (!exists $written{$name}) { push @gaps, "'$name' is missing"; }
  elsif (!length $written{$name}) { push @gaps, "'$name' is empty"; }
  elsif (length $section->{content} && $written{$name} eq $section->{content}) { push @gaps, "'$name' still holds the template text"; }
  elsif ($closes{$name} && $written{$name} =~ ($name =~ /\bissues?\b/i ? $issue : $loose) && $written{$name} !~ /$closing$issue/ && $written{$name} !~ /^none\b/im) { push @gaps, "'$name' names an issue and does not close it. Write 'Closes #<number>'"; }
}
print join(', ', @gaps), "\n" if @gaps;
exit(@gaps ? 1 : 0);
