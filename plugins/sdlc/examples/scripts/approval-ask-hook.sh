#!/bin/sh
set -eu

emit_ask() {
  if command -v jq > /dev/null 2>&1; then
    jq -n --arg reason "$1" '{
      hookSpecificOutput: {
        hookEventName: "PreToolUse",
        permissionDecision: "ask",
        permissionDecisionReason: $reason
      }
    }'
  else
    esc=$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')
    printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"%s"}}\n' "$esc"
  fi
  exit 0
}

input=$(cat)
[ -n "$input" ] || emit_ask "The hook received empty input. Confirm this command before you continue."
command -v jq > /dev/null 2>&1 || emit_ask "jq is not installed, so this hook cannot inspect the command. Confirm this command before you continue."

printf '%s' "$input" | jq -e . > /dev/null 2>&1 || emit_ask "The hook received invalid JSON. Confirm this command before you continue."
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty')
[ -n "$cmd" ] || exit 0

command -v perl > /dev/null 2>&1 || emit_ask "perl is not installed, so this hook cannot inspect the command. Confirm this command before you continue."
printf '%s' "$cmd" | perl -0777 -ne '
  s/\\\n//g;
  tr/\x27"\\//d;
  my $tools = qr/terraform|kubectl|helm|aws|prisma/;
  my $write = qr/^(?:apply|create|delete|replace|patch|edit|scale|rollout|set|label|annotate|exec|cp|drain|cordon|uncordon|taint|run|expose|autoscale|install|upgrade|uninstall|rollback|push|pull|repo|plugin|registry|dependency|package)$/;
  exit 1 if /\$/ && /$tools/;
  my %read = (
    terraform => qr/^(plan|show|output|validate|fmt|version|providers|graph|init|get|state (list|show)|workspace (list|show))$/,
    kubectl => qr/^(get|describe|logs|top|explain|api-resources|api-versions|version|cluster-info|diff|wait|auth can-i|config (view|get-contexts|current-context))$/,
    helm => qr/^(list|ls|status|history|get|show|template|search|lint|version|env|verify)$/,
  );
  my @segs = split /[;&|()`\n]+/;
  my %seen;
  while (defined(my $seg = shift @segs)) {
    next if $seen{$seg}++;
    my $later = $seg =~ s/^\x01//;
    my @w = split " ", $seg;
    while (@w) {
      if ($w[0] =~ /^[A-Za-z_]\w*=/) { shift @w; next }
      if ($w[0] =~ m{^(?:\S*/)?(?:pnpm|npm|yarn|bun|npx|bunx|pnpx)$}) {
        for my $k (1 .. $#w) {
          my $mark = $k > 1 ? "\x01" : "";
          if ($w[$k] =~ /^-[^=]*=(.+)$/) { push @segs, join " ", "\x01$1", @w[$k + 1 .. $#w]; next }
          next if $w[$k] =~ /^-/;
          push @segs, join " ", "$mark$w[$k]", @w[$k + 1 .. $#w];
        }
        @w = ();
        last;
      }
      if ($w[0] =~ m{^(?:\S*/)?timeout$}) {
        shift @w;
        while (@w && $w[0] =~ /^-/) { my $f = shift @w; shift @w if @w && $f =~ /^-[sk]$/ }
        shift @w if @w && $w[0] =~ /^[0-9.]+[smhd]?$/;
        next;
      }
      if ($w[0] =~ m{^(?:\S*/)?(sudo|env|command|exec|time|nohup|nice|eval)$}) {
        my $wrap = $1;
        shift @w;
        while (@w && $w[0] =~ /^-/) {
          my $f = shift @w;
          shift @w if @w && ($f =~ /^(?:-[ughpCDRTUS]|--(?:user|group|host|prompt|chdir|role|type|unset|package|adjustment))$/ || ($wrap eq "nice" && $f eq "-n"));
        }
        next;
      }
      if ($w[0] =~ m{^(?:\S*/)?(?:ba|z|da|k)?sh$}) {
        shift @w;
        my $inline = 0;
        while (@w && $w[0] =~ /^[-+]/) { my $f = shift @w; if ($f =~ /^-[a-z]*c[a-z]*$/) { $inline = 1; last } shift @w if @w && $f =~ /^[-+][oO]$/ }
        if ($inline) { unshift @segs, join " ", @w; @w = () }
      }
      last;
    }
    next unless @w;
    (my $tool = shift @w) =~ s{.*/}{};
    $tool =~ s/\@[^\/]*$//;
    next unless $tool =~ /^(?:$tools)$/;
    my @args;
    while (@w) {
      my $a = shift @w;
      next if $a eq "--";
      if ($a =~ /^-/) { shift @w if $a !~ /=/ && @w && $w[0] !~ /^-/ && $tool ne "terraform" && !@args && !($tool eq "aws" && $a =~ /^--(?:no-.*|debug|cli-auto-prompt)$/) && !($tool =~ /^(?:helm|kubectl)$/ && ($w[0] =~ $read{$tool} || $w[0] =~ $write)); next }
      push @args, $a;
    }
    if ($later) {
      shift @args while $tool eq "prisma" && @args && $args[0] =~ /^prisma(?:\@.*)?$/;
      my $sub = join " ", grep { defined } @args[0, 1];
      exit 1 if $tool eq "terraform" && $sub =~ /^(?:apply|destroy|import|taint|untaint|test|refresh|force-unlock|state (?:rm|mv|push|replace-provider)|workspace (?:new|delete|select))\b/;
      exit 1 if $tool =~ /^(?:kubectl|helm)$/ && (($args[0] // "") =~ $write || ($tool eq "helm" && ($args[0] // "") eq "test"));
      exit 1 if $tool eq "prisma" && $sub =~ /^(?:migrate (?:dev|deploy|reset|resolve)|db (?:push|seed|execute))\b/;
      exit 1 if $tool eq "aws" && defined $args[1] && ($args[1] =~ /^(?:rm|rb|mb|mv|cp|sync)$/ || ($args[1] =~ /-/ && $args[1] !~ /^(describe-|list-|get-)/));
      next;
    }
    if ($tool eq "prisma") { shift @args while @args && $args[0] =~ /^prisma(?:\@.*)?$/; next if "@args" =~ /^(?:generate|format|validate|studio|version|init|debug|-v|migrate (?:status|diff)|db pull)\b/ || !@args; exit 1 }
    if ($tool eq "aws") {
      my ($svc, $act) = @args;
      next if !defined $act || $act =~ /^(describe-|list-|get-|ls$|help$|wait$)/;
      exit 1;
    }
    next unless @args;
    my $sub = join " ", grep { defined } @args[0, 1];
    next if $sub =~ $read{$tool} || ($args[0] // "") =~ $read{$tool};
    exit 1;
  }
  exit 0;
' && exit 0

emit_ask "This command modifies or deletes live infrastructure or schema. Confirm with the designated approver before you continue."
