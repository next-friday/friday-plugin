
secrets_scan() {
  found=
  found_count=0
  if command -v perl > /dev/null 2>&1; then
    ss_out=$(perl -e '
      use strict;
      use warnings;
      my @lit = (
        ["an AWS access key", qr/(AKIA|ASIA)[0-9A-Z]{16}/],
        ["a private key", qr/-----BEGIN [A-Z ]*PRIVATE KEY/],
        ["a GitHub token", qr/(gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{40,})/],
        ["a GitLab token", qr/glpat-[A-Za-z0-9_-]{20,}/],
        ["a Slack token", qr/(xox[abprs]-[A-Za-z0-9-]{10,}|xapp-[0-9]+-[A-Za-z0-9-]{10,}|hooks\.slack\.com\/services\/T[A-Z0-9]+\/B[A-Z0-9]+\/[A-Za-z0-9]+)/],
        ["a Stripe key", qr/(sk|rk)_live_[A-Za-z0-9]{16,}/],
        ["an npm token", qr/npm_[A-Za-z0-9]{36}/],
        ["a Google API key", qr/AIza[0-9A-Za-z_-]{35}/],
        ["a JSON web token", qr/eyJ[A-Za-z0-9_-]{10,}+(*SKIP)\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}/],
      );
      my @val = (
        ["an API secret key", qr/(?:^|[^A-Za-z0-9_.-])(sk-[A-Za-z0-9_-]{32,})/i, 0],
        ["a bearer token", qr/bearer[[:space:]]+([A-Za-z0-9._~+\/=-]{16,})/i, 0],
        ["a password in a URL", qr/(?<=[a-z0-9+.-]):\/\/[^\/:\@ ]+:([^\/\@ \$<{]+)\@/i, 0],
        ["a password value", qr/(?<![a-z0-9_-])(?=[a-z0-9_-]*?(?:password|passwd|pass(?![a-z])|pwd(?![a-z])|secret|api[_-]?key|token))[a-z0-9_-]++["\x27]?[[:space:]]*(?::[[:space:]]*[a-z_][a-z0-9_.\[\]]*[[:space:]]*)?[:=][[:space:]]*["\x27]([^"\x27\$<{ #,;)]{8,})["\x27]/i, 1],
        ["an unquoted secret", qr/^[[:space:]]*(?:-[[:space:]]+(["\x27])?)?(?:export[[:space:]]+)?(?=[A-Za-z0-9_-]*?(?:password|passwd|secret|api[_-]?key|token))[A-Za-z0-9_-]++(?:=|:[[:space:]]+)(?!process\.env)([^[:space:]"\x27\$<{#,;()]{8,})(?(1)\1)[[:space:]]*$/i, 1],
        ["a hardcoded fallback", qr/(?:password|passwd|secret|api[_-]?key|token)[^|\n]*+(*SKIP)\|\|[[:space:]]*["\x27]([^"\x27]{8,})/i, 1],
      );
      my $part = qr/(?:[a-z_-]{1,24}|[a-z-]{0,14}[0-9]{1,3}[a-z]{0,4})/;
      my $plain_url = qr{^[a-z]+://$part(?:\.$part)*(?::[0-9]+)?(?:/(?:\.?$part(?:\.$part)*)?)*\z};
      my $code_path = qr/^[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*\.[A-Za-z_]*(?:password|passwd|secret|key|token)[0-9]?\z/i;
      my $list_label = qr/^(?:[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+|[a-z]+(?:-(?:[a-z]+|[a-z]?[0-9]{1,2}[a-z]{0,2}))+)\z/;
      my $count = 0;
      my (@lit_lines, @val_lines);
      open my $fh, "<", $ARGV[0] or exit 1;
      while (<$fh>) {
        s/AKIAIOSFODNN7EXAMPLE//g;
        s#wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY##g;
        for my $i (0 .. $#lit) {
          my $re = $lit[$i][1];
          my $hits = 0;
          $hits++ while /$re/g;
          if ($hits) {
            $count += $hits;
            push @{$lit_lines[$i]}, $.;
          }
        }
        for my $i (0 .. $#val) {
          my ($re, $names) = ($val[$i][1], $val[$i][2]);
          my $seen = 0;
          while (/$re/g) {
            my ($m, $v) = ($&, $+);
            if ($names) {
              my ($name) = $m =~ /^[^A-Za-z]*([A-Za-z0-9_-]*)/;
              next if defined $name && $name =~ /(hash|regex|pattern|name|arn|type|field|label|path|file|env|var|id|url|header|prefix|region|tokenizer)$/i;
              next if $v =~ /^(test|fake|dummy|example|sample|mock|changeme|placeholder)/i;
              next if $v =~ /^[a-z][a-z0-9]*(_[a-z0-9]+)+$/;
              next if $v =~ $plain_url;
              if ($val[$i][0] eq "an unquoted secret" && $m !~ /^[^A-Za-z]*(?:export[[:space:]]+)?[A-Z0-9_-]+[=:]/) {
                next if $v =~ $code_path;
                next if $m =~ /^[[:space:]]*-/ && $v =~ $list_label;
              }
            }
            if ($v =~ /[A-Za-z]/ && $v =~ /[0-9]/) {
              $count++;
              if (!$seen) {
                push @{$val_lines[$i]}, $.;
                $seen = 1;
              }
            }
          }
        }
      }
      my @parts;
      for my $i (0 .. $#lit) {
        push @parts, $lit[$i][0] . " on line " . join(" ", @{$lit_lines[$i]}) if $lit_lines[$i] && @{$lit_lines[$i]};
      }
      for my $i (0 .. $#val) {
        push @parts, $val[$i][0] . " on line " . join(" ", @{$val_lines[$i]}) if $val_lines[$i] && @{$val_lines[$i]};
      }
      print "$count\n" . join(", ", @parts) . "\n";
    ' "$1" 2> /dev/null) && {
      ss_nl='
'
      found_count=${ss_out%%"$ss_nl"*}
      found=${ss_out#*"$ss_nl"}
      [ "$found" = "$ss_out" ] && found=
      [ -n "$found" ]
      return
    }
  fi
  ss_body=$(mktemp)
  sed -e 's/AKIAIOSFODNN7EXAMPLE//g' -e 's#wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY##g' "$1" > "$ss_body"
  secrets_check 'an AWS access key' '(AKIA|ASIA)[0-9A-Z]{16}'
  secrets_check 'a private key' '-----BEGIN [A-Z ]*PRIVATE KEY'
  secrets_check 'a GitHub token' '(gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{40,})'
  secrets_check 'a GitLab token' 'glpat-[A-Za-z0-9_-]{20,}'
  secrets_check 'a Slack token' '(xox[abprs]-[A-Za-z0-9-]{10,}|xapp-[0-9]+-[A-Za-z0-9-]{10,}|hooks\.slack\.com/services/T[A-Z0-9]+/B[A-Z0-9]+/[A-Za-z0-9]+)'
  secrets_check 'a Stripe key' '(sk|rk)_live_[A-Za-z0-9]{16,}'
  secrets_check 'an npm token' 'npm_[A-Za-z0-9]{36}'
  secrets_check 'a Google API key' 'AIza[0-9A-Za-z_-]{35}'
  secrets_check 'a JSON web token' 'eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}'
  found="${found}${found:+, }a value the hook could not check, because perl did not run"
  found_count=$((found_count + 1))
  rm -f "$ss_body"
  [ -n "$found" ]
}

secrets_check() {
  sc_lines=$(grep -nE -- "$2" "$ss_body" | cut -d: -f1 | tr '\n' ' ')
  [ -n "$sc_lines" ] && found="${found}${found:+, }$1 on line ${sc_lines% }"
  found_count=$((found_count + $(grep -oE -- "$2" "$ss_body" | grep -c '')))
  return 0
}
