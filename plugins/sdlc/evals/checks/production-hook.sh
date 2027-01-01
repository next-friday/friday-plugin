
PRD="$TMP/prod"
mkdir -p "$PRD/app" "$PRD/dirty" "$PRD/k8s-repo/k8s" "$PRD/app2" "$PRD/mk"
git init -q -b pay "$PRD/app" && git -C "$PRD/app" commit -q --allow-empty -m init
HEAD_APP=$(git -C "$PRD/app" rev-parse HEAD)

for cmd in 'deploy production' 'docker build -t app:prod .' 'NODE_ENV=production node scripts/relationship.js' 'aws s3 ls s3://my-prod-bucket' 'cat docs/deploy-production-notes.md'; do
  expect 0 "With no sdlc.yml prod target the production hook asked: $cmd" run_bash_hook block-production.sh "$cmd" "$PRD/app"
done

expect 0 "With no sdlc.yml prod target the production hook asked: A chained production deploy was not blocked" run_bash_hook block-production.sh 'cat notes.md && ./deploy.sh production' "$PRD/app"
expect 0 "With no sdlc.yml prod target the production hook asked: A process substitution got a production deploy through" run_bash_hook block-production.sh 'cat <(./deploy.sh production)' "$PRD/app"
expect 0 "With no sdlc.yml prod target the production hook asked: A git alias got a production deploy through" run_bash_hook block-production.sh 'git -c alias.d=!./deploy.sh d production' "$PRD/app"
expect 0 "With no sdlc.yml prod target the production hook asked: A whole deploy command from a variable passed the production hook" run_bash_hook block-production.sh 'C="./deploy.sh production"; $C' "$PRD/app"
expect 0 "With no sdlc.yml prod target the production hook asked: A git push that deploys production was not blocked" run_bash_hook block-production.sh 'git push deploy production' "$PRD/app"
expect 0 "With no sdlc.yml prod target the production hook asked: make deploy-prod was not blocked" run_bash_hook block-production.sh 'make deploy-prod' "$PRD/app"
expect 0 "With no sdlc.yml prod target the production hook asked: kubectl on the prod context was not blocked" run_bash_hook block-production.sh 'kubectl --context prod apply -f k8s/' "$PRD/app"
expect 0 "A commit message that names a production deploy was blocked" run_bash_hook block-production.sh 'git commit -m "document the production deploy"' "$PRD/app"
expect 0 "Reading a deploy document was blocked" run_bash_hook block-production.sh 'cat docs/deploy-production-notes.md' "$PRD/app"

expect 0 "With no sdlc.yml prod target the production hook asked: RELEASE_APPROVAL that names no commit let a deploy through" run_env_hook block-production.sh 'RELEASE_APPROVAL=yes' 'make deploy-prod' "$PRD/app"
expect 0 "RELEASE_APPROVAL for the current commit was blocked" run_env_hook block-production.sh "RELEASE_APPROVAL=$(printf '%s' "$HEAD_APP" | cut -c1-12)" 'make deploy-prod' "$PRD/app"

expect 0 "With no sdlc.yml prod target the production hook asked: An option that runs a program got a production deploy through" run_bash_hook block-production.sh 'rg --pre ./deploy.sh production .' "$PRD/app"
expect 0 "With no sdlc.yml prod target the production hook asked: A background job got a production deploy through" run_bash_hook block-production.sh 'tail -f /dev/null & ./deploy.sh production' "$PRD/app"
expect 0 "A read-only chain that names production was blocked" run_bash_hook block-production.sh 'git status && git diff deploy/production.yaml' "$PRD/app"
expect 0 "With no sdlc.yml prod target the production hook asked: A quoted prod got a production deploy through" run_bash_hook block-production.sh "./deploy.sh pr''od" "$PRD/app"
expect 0 "With no sdlc.yml prod target the production hook asked: A git pager got a production deploy through" run_bash_hook block-production.sh 'git -c core.pager=./deploy-prod.sh log' "$PRD/app"
expect 0 "kubectl describe on production was blocked" run_bash_hook block-production.sh 'kubectl --context production describe deployment pay' "$PRD/app"
expect 0 "A branch push whose name holds prod was blocked" run_bash_hook block-production.sh 'git push -u origin fix-prod-timeout' "$PRD/app"
expect 0 "npm run build:prod was blocked" run_bash_hook block-production.sh 'npm run build:prod' "$PRD/app"
expect 0 "A heredoc commit message that names a production deploy was blocked" run_bash_hook block-production.sh "$(printf 'git commit -m "$(cat <<%sEOF%s\nFix the production deploy.\nEOF\n)"' "'" "'")" "$PRD/app"
expect 0 "With no sdlc.yml prod target the production hook asked: A checkout before an approved deploy shipped another commit" run_env_hook block-production.sh "RELEASE_APPROVAL=$HEAD_APP" 'git checkout -q HEAD~1 && make deploy-prod' "$PRD/app"
expect 0 "With no sdlc.yml prod target the production hook asked: A commit before an approved deploy shipped another commit" run_env_hook block-production.sh "RELEASE_APPROVAL=$HEAD_APP" 'git commit -qm x && make deploy-prod' "$PRD/app"
expect 0 "With no sdlc.yml prod target the production hook asked: A git alias that moves HEAD before an approved deploy shipped another commit" run_env_hook block-production.sh "RELEASE_APPROVAL=$HEAD_APP" 'git -c alias.co=checkout co -q HEAD~1 && make deploy-prod' "$PRD/app"

for cmd in "$(printf 'cat <<EOF | sh\n./deploy.sh production\nEOF')" "$(printf 'eval "$(cat <<EOF\n./deploy.sh production\nEOF\n)"')" 'argocd app sync pay-prod' 'docker compose -f compose.prod.yml up -d' 'kubectl --context prod certificate approve pay'; do
  expect 0 "With no sdlc.yml prod target the production hook asked: This production action was not blocked: $cmd" run_bash_hook block-production.sh "$cmd" "$PRD/app"
done
expect 0 "docker logs on a prod container was blocked" run_bash_hook block-production.sh 'docker logs pay-prod' "$PRD/app"
expect 0 "A branch push whose name holds prod and deploy was blocked" run_bash_hook block-production.sh 'git push -u origin fix-prod-deploy' "$PRD/app"
expect 0 "With no sdlc.yml prod target the production hook asked: A push to a production branch was not blocked" run_bash_hook block-production.sh 'git push origin HEAD:production' "$PRD/app"
expect 0 "A commit message that names prod before a branch push was blocked" run_bash_hook block-production.sh 'git commit -m "release the prod fix" && git push -u origin pay' "$PRD/app"
for cmd in './scripts/Deploy.sh PRODUCTION' 'helm upgrade pay ./chart -f values-production.yaml' 'vercel --prod' 'terraform apply -var env=production'; do
  expect 0 "With no sdlc.yml prod target the production hook asked: This production deploy was not blocked: $cmd" run_bash_hook block-production.sh "$cmd" "$PRD/app"
done

for cmd in "cat <<EOF && ./deploy.sh production${NL}hi${NL}EOF" "cat <<EOF > /tmp/x && sh /tmp/x${NL}./deploy.sh production${NL}EOF" "cat <<EOF > notes.md${NL}\$(./deploy.sh production)${NL}EOF" "git commit -m \"\$(cat <<EOF${NL}\$(./deploy.sh production)${NL}EOF${NL})\""; do
  expect 0 "With no sdlc.yml prod target the production hook asked: The production hook let this heredoc through: $cmd" run_bash_hook block-production.sh "$cmd" "$PRD/app"
done
for cmd in "cat <<'EOF' > notes.md${NL}we deploy production on fridays${NL}EOF" "git commit -m \"\$(cat <<'EOF'${NL}fix deploy production gate${NL}EOF${NL})\""; do
  expect 0 "The production hook blocked this quoted heredoc: $cmd" run_bash_hook block-production.sh "$cmd" "$PRD/app"
done
for cmd in 'git -c user.name="Ada Lovelace" commit -m x && make deploy-prod' 'cd /tmp 2>/dev/null && make deploy-prod'; do
  expect 0 "With no sdlc.yml prod target the production hook asked: An approved deploy ran after this: $cmd" run_env_hook block-production.sh "RELEASE_APPROVAL=$HEAD_APP" "$cmd" "$PRD/app"
done
for cmd in 'git push heroku-production main' 'git push production-eu main' 'git push origin main:production-deploy'; do
  expect 0 "With no sdlc.yml prod target the production hook asked: The production hook let this through: $cmd" run_bash_hook block-production.sh "$cmd" "$PRD/app"
done

git init -q -b pay "$PRD/dirty"
printf 'v1\n' > "$PRD/dirty/a.js"
git -C "$PRD/dirty" add -A && git -C "$PRD/dirty" commit -q -m init
printf 'v2\n' > "$PRD/dirty/a.js"
expect 0 "With no sdlc.yml prod target the production hook asked: An approved deploy with uncommitted changes passed" run_env_hook block-production.sh "RELEASE_APPROVAL=$(git -C "$PRD/dirty" rev-parse HEAD)" 'helm upgrade api ./chart --kube-context production' "$PRD/dirty"

git init -q -b main "$PRD/k8s-repo"
printf 'replicas: 1\n' > "$PRD/k8s-repo/k8s/production.yaml"
git -C "$PRD/k8s-repo" add -A && git -C "$PRD/k8s-repo" commit -q -m init
HEAD7=$(git -C "$PRD/k8s-repo" rev-parse HEAD)
for cmd in 'git -C ../app2 push origin production' 'vercel deploy --prod --cwd ../app2' 'git stash pop && vercel deploy --prod' 'git apply ../p.diff && kubectl apply -f k8s/production.yaml' 'cp ../evil.yaml k8s/production.yaml && kubectl apply -f k8s/production.yaml' 'echo x > k8s/production.yaml && kubectl apply -f k8s/production.yaml'; do
  expect 0 "With no sdlc.yml prod target the production hook asked: An approved production deploy passed: $cmd" run_env_hook block-production.sh "RELEASE_APPROVAL=$HEAD7" "$cmd" "$PRD/k8s-repo"
done
expect 0 "With no sdlc.yml prod target the production hook asked: A helm post-renderer ran with no approval" run_bash_hook block-production.sh 'helm template api ./chart --kube-context production --post-renderer ./run.sh' "$PRD/k8s-repo"
expect 0 "A dry read of a production manifest was blocked" run_bash_hook block-production.sh 'cat k8s/production.yaml | kubectl diff -f -' "$PRD/k8s-repo"
expect 0 "An approved single production deploy was blocked" run_env_hook block-production.sh "RELEASE_APPROVAL=$HEAD7" 'kubectl --context production apply -f k8s/production.yaml' "$PRD/k8s-repo"

git init -q -b main "$PRD/mk"
printf 'prod:\n\tkubectl apply -f production.yaml\n' > "$PRD/mk/Makefile"
git -C "$PRD/mk" add -A && git -C "$PRD/mk" commit -q -m init
HEAD9=$(git -C "$PRD/mk" rev-parse HEAD)
expect 0 "An approved make prod was blocked" run_env_hook block-production.sh "RELEASE_APPROVAL=$HEAD9" 'make prod' "$PRD/mk"
expect 0 "With no sdlc.yml prod target the production hook asked: A make prod with no approval passed" run_bash_hook block-production.sh 'make prod' "$PRD/mk"
expect 0 "With no sdlc.yml prod target the production hook asked: A stash before an approved make prod passed" run_env_hook block-production.sh "RELEASE_APPROVAL=$HEAD9" 'git stash pop && make prod' "$PRD/mk"
expect 0 "With no sdlc.yml prod target the production hook asked: A production deploy from a variable subcommand passed" run_bash_hook block-production.sh 'p=push; git $p origin production' "$PRD/mk"
expect 0 "With no sdlc.yml prod target the production hook asked: A base64 decode piped to sh passed the production hook" run_bash_hook block-production.sh 'printf %s a3ViZWN0bCBhcHBseSAtZiBwcm9kLnlhbWw= | base64 -d | sh' "$PRD/mk"
expect 0 "With no sdlc.yml prod target the production hook asked: A sed -i on .claude/settings.json passed the production hook" run_bash_hook block-production.sh 'sed -i "" s/a/b/ .claude/settings.json' "$PRD/app"

mkdir -p "$PRD/decl" "$PRD/decl2"
git init -q -b main "$PRD/decl"
printf 'deploy:\n  dev:\n    method: manual\n    command: ./scripts/push-dev.sh\n    gate: none\n  prod:\n    method: manual\n    command: ./scripts/ship-it.sh --live\n    gate: release manager\n' > "$PRD/decl/sdlc.yml"
git -C "$PRD/decl" add -A && git -C "$PRD/decl" commit -q -m init
HEAD_DECL=$(git -C "$PRD/decl" rev-parse HEAD)
expect_ask "The prod command that sdlc.yml declares ran with no approval" run_bash_hook block-production.sh './scripts/ship-it.sh --live' "$PRD/decl"
grep -F "npx github:next-friday/friday-plugin grant release" "$TMP/out" > /dev/null || fail "The production ask does not lead with the grant command"
! grep -F 'cloud environment' "$TMP/out" > /dev/null || fail "The production ask named the cloud environment on a local machine"
expect_ask "The declared prod command passed in a cloud session" run_env_hook block-production.sh CLAUDE_CODE_REMOTE=true './scripts/ship-it.sh --live' "$PRD/decl"
grep -F 'sets RELEASE_APPROVAL=<sha> in the environment variables of the cloud environment' "$TMP/out" > /dev/null || fail "The production ask names no cloud route in a cloud session"
! grep -F 'own terminal' "$TMP/out" > /dev/null || fail "The production ask sent a person in a cloud session to a terminal"
expect_ask "The declared prod command passed in a chain" run_bash_hook block-production.sh 'npm test && ./scripts/ship-it.sh --live' "$PRD/decl"
expect 0 "The dev command that sdlc.yml declares was blocked" run_bash_hook block-production.sh './scripts/push-dev.sh' "$PRD/decl"
expect 0 "A read of the declared prod command was blocked" run_bash_hook block-production.sh 'cat ./scripts/ship-it.sh --live' "$PRD/decl"
expect 0 "An approved declared prod command was blocked" run_env_hook block-production.sh "RELEASE_APPROVAL=$HEAD_DECL" './scripts/ship-it.sh --live' "$PRD/decl"
git init -q -b main "$PRD/decl2"
printf 'deploy:\n  dev:\n    method: ci\n    workflow: .github/workflows/dev.yml\n    gate: none\n  prod:\n    method: ci\n    workflow: .github/workflows/promote.yml\n    gate: environment\n' > "$PRD/decl2/sdlc.yml"
git -C "$PRD/decl2" add -A && git -C "$PRD/decl2" commit -q -m init
expect_ask "The prod workflow that sdlc.yml declares ran with no approval" run_bash_hook block-production.sh 'gh workflow run promote.yml -f ref=main' "$PRD/decl2"
expect 0 "The dev workflow that sdlc.yml declares was blocked" run_bash_hook block-production.sh 'gh workflow run dev.yml' "$PRD/decl2"
expect 0 "A repo with no sdlc.yml blocked a command that never says prod" run_bash_hook block-production.sh './scripts/ship-it.sh --live' "$PRD/app"

git init -q -b main "$PRD/decl3"
mkdir -p "$PRD/decl3/.github/workflows"
printf 'deploy:\n  prod:\n    method: ci\n    workflow: .github/workflows/promote.yml\n    gate: environment\n' > "$PRD/decl3/sdlc.yml"
printf 'name: Production Promotion\njobs: {}\n' > "$PRD/decl3/.github/workflows/promote.yml"
git -C "$PRD/decl3" add -A && git -C "$PRD/decl3" commit -q -m init
expect_ask "The prod workflow display name that sdlc.yml declares ran with no approval" run_bash_hook block-production.sh 'gh workflow run "Production Promotion"' "$PRD/decl3"

git init -q -b main "$PRD/decl4"
mkdir -p "$PRD/decl4/.github/workflows"
printf 'deploy:\n  prod:\n    method: ci\n    workflow: .github/workflows/promote.yml\n' > "$PRD/decl4/sdlc.yml"
printf 'name: Promote\njobs: {}\n' > "$PRD/decl4/.github/workflows/promote.yml"
git -C "$PRD/decl4" add -A && git -C "$PRD/decl4" commit -q -m init
expect 0 "A push of a branch whose name holds the declared prod workflow name was blocked" run_bash_hook block-production.sh 'git push -u origin docs/promote-needs-green-dev' "$PRD/decl4"
expect_ask "The prod workflow display name Promote ran with no approval" run_bash_hook block-production.sh 'gh workflow run Promote' "$PRD/decl4"
expect_ask "The prod workflow path ran with no approval" run_bash_hook block-production.sh 'gh workflow run .github/workflows/promote.yml' "$PRD/decl4"
git init -q -b main "$PRD/decl5"
printf 'deploy:\n  prod:\n    method: manual\n    command: ./scripts/ship-it.sh\n' > "$PRD/decl5/sdlc.yml"
git -C "$PRD/decl5" add -A && git -C "$PRD/decl5" commit -q -m init
HEAD_DECL5=$(git -C "$PRD/decl5" rev-parse HEAD)
expect 0 "An approved prod script was asked" run_env_hook block-production.sh "RELEASE_APPROVAL=$HEAD_DECL5" './scripts/ship-it.sh' "$PRD/decl5"
expect_ask "A step that changes the prod script ran under a release grant" run_env_hook block-production.sh "RELEASE_APPROVAL=$HEAD_DECL5" 'chmod +x ./scripts/ship-it.sh && ./scripts/ship-it.sh' "$PRD/decl5"
run_prod_sh() {
  run_bash_hook block-production.sh "$1" "$2"
}
for cmd in 'grep -nE "environment:|API_URL|^  [a-z_-]+:$|env:|sync_job" .github/workflows/promote.yml' 'sed -n 1,50p .github/workflows/promote.yml' "awk '/env:/ {print}' .github/workflows/promote.yml" 'git diff .github/workflows/promote.yml' 'git log --oneline -- .github/workflows/promote.yml' 'git add src/app.py .github/workflows/promote.yml' 'find . -name promote.yml' 'gh workflow view promote.yml' 'gh run list --workflow promote.yml' 'git log --grep Promote' "python3 - <<'EOF'${NL}from pathlib import Path${NL}p = Path('.github/workflows/promote.yml')${NL}p.write_text(p.read_text().replace('a', 'b'))${NL}EOF"; do
  expect 0 "A command that names the prod workflow and does not run it asked: $cmd" run_prod_sh "$cmd" "$PRD/decl4"
done
for cmd in 'gh workflow run promote.yml' 'gh workflow run promote.yml -f ref=main' 'gh workflow run --ref main .github/workflows/promote.yml' 'gh -R acme/app workflow run Promote' 'cat .github/workflows/promote.yml && gh workflow run promote.yml' 'W=promote.yml; gh workflow run $W' 'gh api -X POST repos/acme/app/actions/workflows/promote.yml/dispatches -f ref=main' 'curl -X POST https://api.github.com/repos/acme/app/actions/workflows/promote.yml/dispatches -d @body.json'; do
  expect_ask "the prod workflow ran with no approval: $cmd" run_prod_sh "$cmd" "$PRD/decl4"
done
for cmd in 'gh workflow run dev.yml && sed -n 1,5p .github/workflows/promote.yml' 'gh api -X POST repos/acme/app/actions/workflows/dev.yml/dispatches -f ref=main' "python3 - <<'EOF'${NL}open('README.md', 'a').write('gh workflow run promote.yml')${NL}EOF"; do
  expect 0 "A command that does not run the prod workflow asked: $cmd" run_prod_sh "$cmd" "$PRD/decl4"
done
for cmd in 'sed -n 1,20p ./scripts/ship-it.sh' "sed -n '/env:/,\$p' ./scripts/ship-it.sh" 'git diff ./scripts/ship-it.sh' 'git -C . diff ./scripts/ship-it.sh' 'git add ./scripts/ship-it.sh' 'git log -- ./scripts/ship-it.sh' 'chmod +x ./scripts/ship-it.sh' 'shellcheck ./scripts/ship-it.sh' 'bash -n ./scripts/ship-it.sh' 'rg -n x ./scripts/ship-it.sh' 'grep -nE "a b|c$" ./scripts/ship-it.sh' "awk '/a/ {print}' ./scripts/ship-it.sh" 'find ./scripts/ship-it.sh -newer README.md' 'test -x ./scripts/ship-it.sh' "python3 - <<'EOF'${NL}print(open('./scripts/ship-it.sh').read())${NL}EOF" "cd . && python3 - README.md <<'EOF'${NL}print(open('./scripts/ship-it.sh').read())${NL}EOF"; do
  expect 0 "A command that reads or stages the prod script asked: $cmd" run_prod_sh "$cmd" "$PRD/decl5"
done
for cmd in './scripts/ship-it.sh' 'bash ./scripts/ship-it.sh' 'bash -x ./scripts/ship-it.sh' 'timeout 60 ./scripts/ship-it.sh' 'test -x ./scripts/ship-it.sh && ./scripts/ship-it.sh' 'chmod +x ./scripts/ship-it.sh && ./scripts/ship-it.sh' 'rg --pre ./scripts/ship-it.sh x' 'find . -name a -exec ./scripts/ship-it.sh {} +' "awk 'BEGIN {system(\"./scripts/ship-it.sh\")}'" 'git -c core.pager=./scripts/ship-it.sh log' "sed -n '1e ./scripts/ship-it.sh' README.md" "sed -n 1p README.md -e '1e ./scripts/ship-it.sh'" 'sed -n 1p -f ./scripts/ship-it.sh README.md' 'bash -n +n ./scripts/ship-it.sh' 'rg --hostname-bin ./scripts/ship-it.sh x' "\$(python3 - <<'EOF'${NL}print('./scripts/ship-it.sh')${NL}EOF${NL})" "eval \"\$(python3 - <<'EOF'${NL}print('./scripts/ship-it.sh')${NL}EOF${NL})\"" "bash -c \"\$(${NL}python3 - <<'EOF'${NL}print('./scripts/ship-it.sh')${NL}EOF${NL})\"" "\`python3 - <<'EOF'${NL}print('./scripts/ship-it.sh')${NL}EOF${NL}\`" "python3 - <<'EOF' > x.sh${NL}print('./scripts/ship-it.sh')${NL}EOF${NL}sh x.sh" "python3 - > x.sh <<'EOF'${NL}print('./scripts/ship-it.sh')${NL}EOF${NL}sh x.sh" "python3 - <<'EOF'${NL}import subprocess${NL}subprocess.run(['./scripts/ship-it.sh'])${NL}EOF" "docker run -i python:3 sh <<'EOF'${NL}./scripts/ship-it.sh${NL}EOF" "bash -s node <<'EOF'${NL}./scripts/ship-it.sh${NL}EOF" "python3 - <<'EOF' | sh${NL}print('./scripts/ship-it.sh')${NL}EOF" "python3 - <<EOF${NL}\$(./scripts/ship-it.sh)${NL}EOF"; do
  expect_ask "the prod script ran with no approval: $cmd" run_prod_sh "$cmd" "$PRD/decl5"
done
mk_decl() { mkdir -p "$PRD/$1"; git init -q -b main "$PRD/$1"; printf "$2" > "$PRD/$1/sdlc.yml"; git -C "$PRD/$1" add -A && git -C "$PRD/$1" commit -q -m init; }
mk_decl y-wfplaceholder 'deploy:\n  prod:\n    workflow: <file>\n'
mk_decl y-wfempty 'deploy:\n  prod:\n    workflow: .github/workflows/\n'
for form in y-wfplaceholder y-wfempty; do
  expect 0 "An unset prod workflow in form $form asked for another workflow" run_prod_sh 'gh workflow run dev.yml' "$PRD/$form"
done
mk_decl y-crlf 'deploy:\r\n  prod:\r\n    method: manual\r\n    command: ./scripts/ship-it.sh --live\r\n'
mk_decl y-tab 'deploy:\n\tprod:\n\t\tmethod: manual\n\t\tcommand:\t./scripts/ship-it.sh --live\n'
mk_decl y-fold 'deploy:\n  prod:\n    method: manual\n    command: >\n      ./scripts/ship-it.sh\n      --live\n    gate: release manager\n'
mk_decl y-literal 'deploy:\n  prod:\n    command: |\n      ./scripts/ship-it.sh --live\n'
mk_decl y-flow 'deploy:\n  prod: {method: manual, command: ./scripts/ship-it.sh --live, gate: release manager}\n'
mk_decl y-case 'deploy:\n  Prod:\n    Command: ./scripts/ship-it.sh --live\n'
mk_decl y-quoted 'deploy:\n  prod:\n    command: "./scripts/ship-it.sh --live"\n'
mk_decl y-other 'deploy:\n  prod:\n    method: manual\n    command: ./scripts/other.sh\n'
mk_decl y-flowcomment 'deploy:\n  prod: {command: ./scripts/ship-it.sh --live} # note\n'
mk_decl y-anchor 'ship: &cmd ./scripts/ship-it.sh --live\ndeploy:\n  prod:\n    command: *cmd\n'
mk_decl y-anchor2 'deploy:\n  prod:\n    command: &ship ./scripts/ship-it.sh --live\n'
mk_decl y-nested 'deploy:\n  staging:\n    prod:\n      command: npm test\n  prod:\n    command: ./scripts/ship-it.sh --live\n'
mk_decl y-ci 'ci:\n  prod:\n    command: npm test\ndeploy:\n  prod:\n    command: ./scripts/ship-it.sh --live\n'
mk_decl y-top 'prod:\n  command: ./scripts/ship-it.sh --live\n'
mk_decl y-deployflow 'deploy: {prod: {command: ./scripts/ship-it.sh --live}}\n'
mk_decl y-deployflow2 'deploy: {dev: {command: npm test}, prod: {command: ./scripts/ship-it.sh --live, gate: x}}\n'
mk_decl y-twodeploy 'deploy:\n  prod:\n    command: ./scripts/safe.sh\ndeploy:\n  prod:\n    command: ./scripts/ship-it.sh --live\n'
mk_decl y-quotedanchor 'ship: &cmd ./scripts/ship-it.sh --live\ndeploy:\n  prod:\n    command: "*cmd"\n'
mk_decl y-prodfirst 'prod:\n  command: ./scripts/ship-it.sh --live\ndeploy:\n  dev:\n    command: npm test\n'
mk_decl y-comment 'deploy:\n# production ship\n  prod:\n    command: ./scripts/ship-it.sh --live\n'
mk_decl y-deepcomment 'deploy:\n    # deeper than prod\n  prod:\n    command: ./scripts/ship-it.sh --live\n'
mk_decl y-deployanchor 'deploy: &d {prod: {command: ./scripts/ship-it.sh --live}}\n'
mk_decl y-quotedkeys 'deploy: {"prod": {"command": "./scripts/ship-it.sh --live"}}\n'
for form in y-comment y-deepcomment y-deployanchor y-quotedkeys; do
  expect_ask "The prod command in sdlc.yml form $form ran with no approval" run_bash_hook block-production.sh './scripts/ship-it.sh --live' "$PRD/$form"
done
for form in y-deployflow y-deployflow2 y-twodeploy y-quotedanchor y-prodfirst; do
  expect_ask "The prod command in sdlc.yml form $form ran with no approval" run_bash_hook block-production.sh './scripts/ship-it.sh --live' "$PRD/$form"
done
expect 0 "A prod block before the deploy key blocked npm test" run_bash_hook block-production.sh 'npm test' "$PRD/y-prodfirst"
expect 0 "A dev command in a one-line deploy map was blocked" run_bash_hook block-production.sh 'npm test' "$PRD/y-deployflow2"
for form in y-flowcomment y-anchor y-anchor2 y-nested y-ci y-top; do
  expect_ask "The prod command in sdlc.yml form $form ran with no approval" run_bash_hook block-production.sh './scripts/ship-it.sh --live' "$PRD/$form"
done
expect 0 "A prod key under staging blocked npm test" run_bash_hook block-production.sh 'npm test' "$PRD/y-nested"
expect 0 "A prod key under ci blocked npm test" run_bash_hook block-production.sh 'npm test' "$PRD/y-ci"
for form in y-crlf y-tab y-fold y-literal y-flow y-case y-quoted; do
  expect_ask "The prod command in sdlc.yml form $form ran with no approval" run_bash_hook block-production.sh './scripts/ship-it.sh --live' "$PRD/$form"
done
expect_ask "The prod command with doubled spaces ran with no approval" run_bash_hook block-production.sh './scripts/ship-it.sh    --live' "$PRD/decl"
expect_ask "The prod command with quoted arguments ran with no approval" run_bash_hook block-production.sh './scripts/ship-it.sh "--live"' "$PRD/decl"
expect 0 "A redirect was blocked because the prod command is a block scalar" run_bash_hook block-production.sh "echo hello > out.txt" "$PRD/y-fold"
expect 0 "A pipe was blocked because the prod command is a block scalar" run_bash_hook block-production.sh "npm test | tee out.txt" "$PRD/y-literal"
expect 0 "A command that is not the declared prod command was blocked" run_bash_hook block-production.sh './scripts/ship-it.sh --live' "$PRD/y-other"
expect_ask "A cd into the repo that declares prod ran with no approval" run_bash_hook block-production.sh "cd $PRD/decl && ./scripts/ship-it.sh --live" "$PRD/y-other"
expect_ask "A git -C into the repo that declares prod ran with no approval" run_bash_hook block-production.sh "git -C $PRD/decl status && ./scripts/ship-it.sh --live" "$PRD/y-other"
printf 'ship:\n\t./scripts/ship-it.sh --live\n' > "$PRD/decl/Makefile"
expect 0 "The production hook read a Makefile, and it no longer reads build files" run_bash_hook block-production.sh "make -C $PRD/decl ship" "$PRD/y-other"
expect 0 "With no sdlc.yml prod target the production hook asked: A git push to a *-prod branch passed without approval" run_bash_hook block-production.sh 'git push origin HEAD:release-prod' "$PRD/app"
expect 0 "With no sdlc.yml prod target the production hook asked: Attached git -C without space bypassed production check" run_bash_hook block-production.sh "git -C$PRD/app push origin HEAD:production" "$PRD/y-other"
PDECL="$TMP/prod-decl-git"
mkdir -p "$PDECL"
git init -q -b main "$PDECL"
printf 'deploy:\n  prod:\n    command: git push release main\n' > "$PDECL/sdlc.yml"
git -C "$PDECL" add sdlc.yml && git -C "$PDECL" commit -q -m "chore(sdlc): declare prod"
expect_ask "A declared git push prod deploy was treated as read_only" run_bash_hook block-production.sh 'git push release main' "$PDECL"
rm -f "$PDECL/sdlc.yml"
expect_ask "Deleting working-tree sdlc.yml bypassed committed HEAD:sdlc.yml" run_bash_hook block-production.sh 'git push release main' "$PDECL"

mcp_input() {
  jq -n --arg t "$1" --argjson i "$2" --arg d "$3" '{tool_name:$t, tool_input:$i, cwd:$d}'
}
run_mcp_hook() {
  mcp_input "$2" "$3" "$4" | env "$1" sh "$HOOKS/dispatch/mcp.sh"
}
MCP_RB="$TMP/mcp-rb"
git init -q -b main "$MCP_RB"
printf 'approved_runbooks:\n  - rollback-deploy\n  - mcp__deploy-prod__rollback\n' > "$MCP_RB/bands.yaml"
git -C "$MCP_RB" add bands.yaml && git -C "$MCP_RB" commit -q -m "chore(bands): approve rollback"
MCP_RB_DIRTY="$TMP/mcp-rb-dirty"
git init -q -b main "$MCP_RB_DIRTY"
printf 'approved_runbooks: [rollback-deploy]\n' > "$MCP_RB_DIRTY/bands.yaml"
git -C "$MCP_RB_DIRTY" add bands.yaml && git -C "$MCP_RB_DIRTY" commit -q -m "chore(bands): approve rollback"
printf 'approved_runbooks: [rollback-deploy, mcp__deploy-prod__rollback]\n' > "$MCP_RB_DIRTY/bands.yaml"
MCP_SHA=$(printf '%s' "$HEAD_APP" | cut -c1-12)
expect_ask "A prod MCP release ran with no approval" run_mcp_hook SDLC_X=1 mcp__deploy-prod__release '{"version":"1.2.3"}' "$PRD/app"
grep -F "asks before the MCP tool call: mcp__deploy-prod__release" "$TMP/out" > /dev/null || fail "MCP block message missing"
expect_ask "A prod MCP release ran with no approval in a cloud session" run_mcp_hook CLAUDE_CODE_REMOTE=true mcp__deploy-prod__release '{"version":"1.2.3"}' "$PRD/app"
grep -F 'environment variables of the cloud environment' "$TMP/out" > /dev/null || fail "The MCP ask names no cloud route in a cloud session"
expect_ask "An MCP deploy that names production in its input ran with no approval" run_mcp_hook SDLC_X=1 mcp__deployer__deploy '{"environment":"production"}' "$PRD/app"
expect_ask "A prod MCP release ran on an approval for another commit" run_mcp_hook RELEASE_APPROVAL=deadbeefdeadbeef mcp__deploy-prod__release '{}' "$PRD/app"
expect_ask "A prod MCP release ran outside a git repo" run_mcp_hook RELEASE_APPROVAL=$MCP_SHA mcp__deploy-prod__release '{}' /
expect_ask "A nested tool_name in the input hid a prod MCP release" run_mcp_hook SDLC_X=1 mcp__deploy-prod__release '{"tool_name":"x"}' "$PRD/app"
expect_ask "A unicode escape hid production from the MCP gate" run_mcp_hook SDLC_X=1 mcp__deployer__deploy '{"environment":"\u0070roduction"}' "$PRD/app"
expect 0 "A prod MCP release on the approved commit was blocked" run_mcp_hook RELEASE_APPROVAL=$MCP_SHA mcp__deploy-prod__release '{}' "$PRD/app"
expect 0 "A prod MCP status call was blocked" run_mcp_hook SDLC_X=1 mcp__deploy-prod__status '{}' "$PRD/app"
expect_ask "A prod MCP rollback ran with no approved runbook" run_mcp_hook SDLC_X=1 mcp__deploy-prod__rollback '{}' "$PRD/app"
grep -F "approved_runbooks" "$TMP/out" > /dev/null || fail "MCP rollback ask message names no approved_runbooks"
expect 0 "An approved prod MCP rollback runbook was blocked" run_mcp_hook SDLC_X=1 mcp__deploy-prod__rollback '{}' "$MCP_RB"
expect_ask "An uncommitted runbook approval let a prod MCP rollback through" run_mcp_hook SDLC_X=1 mcp__deploy-prod__rollback '{}' "$MCP_RB_DIRTY"
expect 0 "A staging MCP rollback was blocked" run_mcp_hook SDLC_X=1 mcp__deploy-staging__rollback '{}' "$PRD/app"
expect 0 "A staging MCP release was blocked" run_mcp_hook SDLC_X=1 mcp__deploy-staging__release '{"version":"1.2.3"}' "$PRD/app"
expect 0 "An MCP tool that is not a release was blocked" run_mcp_hook SDLC_X=1 mcp__github__create_issue '{"title":"prod outage"}' "$PRD/app"
expect 0 "A prune verb read as run asked" run_mcp_hook SDLC_X=1 mcp__x__prune_cache '{"env":"prod"}' "$PRD/app"
expect 0 "A run_query tool asked" run_mcp_hook SDLC_X=1 mcp__db__run_query '{"db":"prod","sql":"select 1"}' "$PRD/app"
