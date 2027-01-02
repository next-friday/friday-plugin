use strict;
use warnings;

my ($path, $old_file, @new_files) = @ARGV;
my %starts = (
  js => qr{(?:it|test|describe|test\.describe)(?:\.each)?[(`]|import\b(?!\s*['"(])},
  py => qr{(?:async\s+)?def\s+test_\w+\(|class\s+Test\w*\b},
  go => qr{func\s+(?!TestMain\b)Test\w*\(},
);
my $language = $path =~ /\.[cm]?[jt]sx?$/i ? 'js' : $path =~ /\.py$/i ? 'py' : $path =~ /\.go$/i ? 'go' : exit 1;
my $start = $starts{$language};
my $reaches_old_tests = qr{\b(?:it|test|describe)(?:\.\w+)*\.(?:only|skip|fixme|skipIf)\b|\.\w*[mM]ock\(|\b(?:process\.exit|os\.Exit|os\._exit|sys\.exit)\(};
my $opens = qr{(?:[\[(\{,:`]|=>)$};

sub lines_of {
  open my $handle, '<:raw', $_[0] or exit 1;
  return map { s/\r?\n?\z//r } <$handle>;
}

sub names_in {
  return map { /^\s*(?:async\s+)?(?:def|class)\s+(\w+)/ ? $1 : () } @_;
}

my @committed = lines_of($old_file);
my $found = 0;
my %taken;

sub only_new_tests {
  my ($next, @added) = @_;
  my ($indent, $open);
  for my $line (@added) {
    my ($lead, $text) = $line =~ /^(\s*)(\S.*?)\s*$/ or next;
    return 0 if $text =~ $reaches_old_tests;
    $indent //= $lead;
    if ($lead ne $indent) {
      return 0 unless $open && index($lead, $indent) == 0;
      next;
    }
    my $closes = $open && $text =~ /^[\])}`][^;]*;?$/;
    my $begins = (!$open || $language eq 'py') && $text =~ /^$start[^;]*;?$/;
    return 0 unless ($closes || $begins) && $text =~ /$opens|[)};'"]$/;
    return 0 if grep { $taken{$_}++ } names_in($line);
    $open = $text =~ $opens;
  }
  return 1 unless defined $indent;
  $found = 1;
  return 0 if $open && $language ne 'py';
  return !defined $next || length($next =~ /^(\s*)/ ? $1 : '') <= length $indent;
}

for my $new_file (@new_files) {
  my @old = @committed;
  my @added;
  %taken = map { $_ => 1 } names_in(@old);
  for my $line (lines_of($new_file), undef) {
    if (@old ? defined $line && $line eq $old[0] : !defined $line) {
      my ($next) = grep { /\S/ } @old;
      exit 1 unless only_new_tests($next, @added);
      @added = ();
      shift @old;
    } else {
      exit 1 unless defined $line;
      push @added, $line;
    }
  }
}
exit($found ? 0 : 1);
