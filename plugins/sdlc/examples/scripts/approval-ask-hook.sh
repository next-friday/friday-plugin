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
  s/(^|[\s=])(?:""|\x27\x27)(?=\s|$)/$1_/g;
  tr/\x27"\\//d;
  my $tools = qr/terraform|kubectl|helm|aws|prisma/;
  my $write = qr/^(?:apply|create|delete|replace|patch|edit|scale|rollout|set|label|annotate|exec|cp|drain|cordon|uncordon|taint|run|expose|autoscale|install|upgrade|uninstall|rollback|push|pull|repo|plugin|registry|dependency|package|dep|del|un|secrets|login|logout|debug|certificate|attach|port-forward|auth|config)$/;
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
    push @segs, $seg =~ /\s-(?:exec|execdir|ok|okdir)(?=\s+(.*))/g;
    my @w = split " ", $seg;
    while (@w) {
      if ($w[0] =~ /^[A-Za-z_]\w*=/ || $w[0] =~ /^(?:_|then|do|else|elif|if|while|until|!|\{)$/) { shift @w; next }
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
      if ($w[0] =~ m{^(?:\S*/)?xargs$}) {
        shift @w;
        while (@w && $w[0] =~ /^-/) { my $f = shift @w; shift @w if @w && $f =~ /^(?:-\w*[IJnPLaEsdRS]|--(?:arg-file|delimiter|max-args|max-procs|max-chars))$/ }
        next;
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
        while (@w && $w[0] =~ /^(?:-|_$)/) {
          my $f = shift @w;
          @w = () if $wrap eq "command" && $f =~ /^-[vV]$/;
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
    my $raw = $w[0];
    (my $tool = shift @w) =~ s{.*/}{};
    $tool =~ s/\@[^\/]*$//;
    next unless $tool =~ /^(?:$tools)$/;
    my @args;
    while (@w) {
      my $a = shift @w;
      next if $a eq "--";
      if ($a =~ /^-/) { shift @w if $a !~ /=/ && @w && $w[0] !~ /^-/ && $tool ne "terraform" && !@args && !($tool eq "aws" && $a =~ /^--(?:no-.*|debug|cli-auto-prompt)$/) && !($tool =~ /^(?:helm|kubectl)$/ && $a !~ /^(?:-n|--namespace|--context|--kube-context|--kubeconfig|--cluster|--user|--as|-s|--server|--token)$/ && ($w[0] =~ $read{$tool} || $w[0] =~ $write)); next }
      push @args, $a;
    }
    if ($later) {
      next if $raw =~ /^\@/ || !@args;
      my %cmds = (
        terraform => qr/^(?:apply|console|destroy|env|fmt|force-unlock|get|graph|import|init|login|logout|metadata|output|plan|providers|refresh|show|state|taint|test|untaint|validate|version|workspace)$/,
        kubectl => qr/^(?:create|get|run|expose|delete|apply|annotate|autoscale|certificate|cluster-info|top|cordon|uncordon|drain|taint|describe|logs|attach|exec|port-forward|proxy|cp|auth|debug|events|diff|patch|replace|wait|rollout|scale|set|label|edit|kustomize|config|plugin|version|api-resources|api-versions|explain|alpha)$/,
        helm => qr/^(?:create|dependency|dep|env|get|history|install|lint|list|ls|package|plugin|pull|push|registry|repo|rollback|search|show|status|template|test|uninstall|un|del|delete|upgrade|verify|version|secrets|diff|login|logout)$/,
        prisma => qr/^(?:init|generate|migrate|db|studio|format|validate|version|debug|prisma(?:\@.*)?)$/,
        aws => qr/^(?!(?:run|build|test|dev|lint|start|install|exec|add|watch|ci|serve|preview|typecheck|type-check)$)[a-z][a-z0-9-]*$/,
      );
      next if $args[0] !~ $cmds{$tool};
    }
    if ($tool eq "prisma") { shift @args while @args && $args[0] =~ /^prisma(?:\@.*)?$/; next if "@args" =~ /^(?:generate|format|validate|studio|version|init|debug|-v|migrate (?:status|diff)|db pull)\b/ || !@args; exit 1 }
    if ($tool eq "aws") {
      my ($svc, $act) = @args;
      next if !defined $act || $act =~ /^(describe-|list-|get-|ls$|help$|wait$)/ || ($svc eq "logs" && $act eq "tail" && !grep { /^(?:delete|put|create|tag|untag|associate|disassociate|cancel|start|stop)-/ } @args);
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
