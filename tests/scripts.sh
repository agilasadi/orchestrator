#!/usr/bin/env bash
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
server=""
trap '[ -z "$server" ] || kill "$server" 2>/dev/null; rm -r "$tmp"' EXIT
passed=0 failed=0
unset ORCHESTRATOR_REFS ORCHESTRATOR_BOARD ORCHESTRATOR_RELEASE_REPO ORCHESTRATOR_PRODUCT_DECISIONS
TODAY=2026-10-22
TOMORROW=2026-10-23

check() {
  local hit=0
  printf '%s\n' "$2" | grep -qE -- "$3" && hit=1
  if [ "$hit" = "$([ "${4-}" = absent ] && echo 0 || echo 1)" ]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    printf 'FAIL %s\n  wanted %s%s\n  in:\n%s\n' "$1" "${4:+no }" "$3" "$(printf '%s\n' "$2" | sed 's/^/    /')"
  fi
}

with_topics() {  # <log> <name>...: an open topic per name, the TODO of its notes and its page naming the user next
  local log="$1" name file
  shift
  for name in "$@"; do
    file="$(bash "$root/scripts/topics.sh" "$log" add "$name" 2>&1 | sed -n 's/^added: .* · //p')"
    [ -n "$file" ] || continue
    todo "$(dirname "$log")/notes/$(basename "$file")" 'you — act on it'
    page_next "$log" "$name"
  done
}
page_next() {  # <log> <name>: its topic's page lists a step for the user, as a goal that needs them takes
  bash "$root/scripts/topics.sh" "$1" next add "$2" --do other --say 'Act on it' > /dev/null
}
todo() {  # <a topic's notes> <after **Next:**> [<TODO lines>]: their TODO rewritten so
  NEXT_LINE="**Next:** $2" STEPS="${3-}" awk '
    /^## / { todo = ($0 == "## TODO") }
    todo && !/^## / { next }
    { print }
    todo { print ""; print ENVIRON["NEXT_LINE"]; if (ENVIRON["STEPS"] != "") { print ""; print ENVIRON["STEPS"] }
      print "" }' "$1" > "$1.new"
  mv "$1.new" "$1"
}

mkdir -p "$tmp/stubs" "$tmp/logs/builds" "$tmp/workspace"
for tool in docker lsof; do printf '#!/bin/sh\nexit 1\n' > "$tmp/stubs/$tool"; done
cat > "$tmp/stubs/gh" <<'EOF'
#!/bin/sh
case "$1 $2 $3 ${5-}" in
  'pr view 61 acme/orders') echo 'OPEN false -'; exit 0 ;;
  'pr view 62 acme/orders') echo 'OPEN true -'; exit 0 ;;
  'pr view 63 acme/orders') echo 'MERGED false 2026-10-21T10:00:00Z'; exit 0 ;;
  'pr view 64 acme/orders') echo 'CLOSED false 2026-10-20T09:00:00Z'; exit 0 ;;
  'pr view 65 acme/orders') echo 'HTTP 401: Bad credentials (https://api.github.com/graphql)' >&2; exit 1 ;;
esac
case "$3" in
  */pull/41) printf 'MERGED\t2026-10-21T10:00:00Z\nFixes the export.\n\n## Deploy steps\n\n'
    printf '1. `php artisan db:seed --class=ExportSeeder --force`\n2. `php artisan cache:clear`\n' ;;
  */pull/42) printf 'MERGED\t2026-10-21T11:00:00Z\nNo steps here.\n' ;;
  */pull/43) printf 'OPEN\t\n## Deploy steps\n1. `php artisan migrate`\n' ;;
  */pull/44) printf 'MERGED\t2026-10-20T09:00:00Z\n## Deploy steps\n1. `php artisan db:seed --force`\n' ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$tmp/stubs/"*
STUBBED="$tmp/stubs:/usr/bin:/bin:/usr/sbin:/sbin"
export ORCHESTRATOR_GH="$tmp/stubs/gh"
PR=https://github.com/acme/orders/pull
DOCS=https://github.com/acme/orders/wiki/docs

cat > "$tmp/logs/2026-10-21.md" <<EOF
# Orchestrator log 2026-10-21

## Current state

Updated 17:22 · closed by /end-orchestration

**Goals**
- Order export · needs you: run [#41]($PR/41) seeder · p1
- Tier rows · waiting on Zoe: column order · $PR/42
- Pricing page · needs you: demo tomorrow · p1
- Reminder emails · waiting on QA: retest [#43]($PR/43)
- Old export · needs you: confirm $PR/44 ran

**Builds**
- orders-v2 (abc) · live · builds/orders-v2.md · switched $TODAY
- checkout-v1 (def) · parked · builds/checkout-v1.md · switched 2026-10-16

**Carry over** (written at close)
| Task | State | Needs you |
|---|---|---|
| Order export (abc) | built, not pushed | run the seeder |
| Worktree cleanup (ghi) | script fix proposed | OK the script fix; run the delete command |
| Old export (jkl) | shipped | — |

**Decisions**
- Zoe 16:00: launch moved to $TOMORROW
- Dave 16:30: #44 deploy steps ran
- backup at hooks/pre-push.bak-$TODAY, written $TODAY

**Next**
- Order export: send the seeder message to Dave
- (me) merge quality into the release branch

## Tasks

### T1 · 09:00 · Order export (abc)
- Asked: "export the orders"
EOF
{
  sed '/^\*\*Next\*\*/,$d' "$tmp/logs/2026-10-21.md"
  echo '**Queued**'
  for n in $(seq 1 20); do echo "- queued task $n"; done
  echo
  sed -n '/^\*\*Next\*\*/,$p' "$tmp/logs/2026-10-21.md"
} > "$tmp/long.md"
printf '# Orchestrator log %s\n\n## Current state\n\nUpdated 09:00\n\n**Goals**\n- none\n\n## Tasks\n\n### T1 · a\n' \
  "$TODAY" > "$tmp/logs/$TODAY.md"
printf '### T7 · b\n### T3 · c\n' >> "$tmp/logs/$TODAY.md"
{
  printf 'name\tstate\twhy\tlink\tagent\tpriority\tfrom\n'
  printf 'Order export\tneeds you\trun [#41](%s) seeder\t%s\tae2834\tp1\t\n' "$PR/41" "$PR/41"
  printf 'Tier rows\twaiting on Zoe\tcolumn order\t%s\t\tp2\t2026-10-20\n' "$PR/42"
  printf 'Release notes\tbuilt\tmerge it\t%s\t\tp3\t\n' "$PR/43"
  printf 'Docs site\trunning\twrite [the docs](%s)\t%s\tae77f1\tp2\t\n' "$DOCS" "$DOCS"
} > "$tmp/logs/2026-10-21.goals.tsv"
printf '# orders-v2\n\nDemo for Mallory %s.\nMerged on %s, pushed %s.\n' "$TOMORROW" "$TODAY" "$TODAY" \
  > "$tmp/logs/builds/orders-v2.md"
printf '# checkout-v1\n\nReview call 22 Oct with Zoe.\nOct 220 is not a date.\n' > "$tmp/logs/builds/checkout-v1.md"
printf '# Builds\n\nExample: demo %s.\n' "$TODAY" > "$tmp/logs/builds/README.md"

with_topics "$tmp/logs/$TODAY.md" 'Order export' 'Tier rows'
pickup="$(ORCHESTRATOR_DATE=$TODAY bash "$root/scripts/pickup.sh" "$tmp/logs/2026-10-21.md" \
  "$tmp/logs/$TODAY.md" "$tmp/logs/builds")"
check 'pickup counts the Next lines' "$pickup" '^next: 2 lines under Next in 2026-10-21\.md'
check 'pickup prints each Next line' "$pickup" '^- \(me\) merge quality into the release branch$'
check 'pickup numbers the next task after the highest one today' "$pickup" '^next task: T8$'
check 'pickup lists a Carry over row waiting on the user whose task has no goal' "$pickup" \
  '^- Worktree cleanup \(ghi\) · needs you: OK the script fix; run the delete command$'
check 'pickup counts those rows' "$pickup" '^carry: 1 Carry over rows waiting on you with no goal'
check 'pickup skips a row whose task has a goal today, or that waits on no one' "$pickup" \
  'Order export \(abc\) · needs you|Old export' absent
check 'pickup flags a line saying tomorrow' "$pickup" '^- 2026-10-21\.md: - Pricing page · needs you: demo tomorrow'
check "pickup flags a line naming tomorrow's date" "$pickup" '^- 2026-10-21\.md: - Zoe 16:00: launch moved to'
check 'pickup flags a build manifest naming a due date' "$pickup" "^- orders-v2\.md: Demo for Mallory $TOMORROW"
check "pickup flags today's date written as 22 Oct" "$pickup" '^- checkout-v1\.md: Review call 22 Oct with Zoe'
check 'pickup counts every due line' "$pickup" '^due: 4 lines name today \(2026-10-22\) or tomorrow \(2026-10-23\)'
check 'pickup skips a switched stamp' "$pickup" 'orders-v2 \(abc\) · live' absent
check 'pickup skips a date inside a file name or a written stamp' "$pickup" 'pre-push\.bak' absent
check 'pickup skips merged and pushed stamps' "$pickup" 'Merged on' absent
check 'pickup skips a number that only starts like the day' "$pickup" 'Oct 220' absent
check 'pickup skips the builds README' "$pickup" 'README' absent
check 'pickup stays quiet under 30 lines' "$pickup" '^warning:' absent
check 'pickup carries the earlier goals through goals.sh' "$pickup" '^goals: carried 2 from 2026-10-21; refused 2'
check 'pickup drops a why link that repeats the goal'"'"'s own link, and says so' "$pickup" \
  '^goals: Order export: the why.s link to the goal.s own link dropped'
check 'pickup refuses a running goal: its agent ended with the session' "$pickup" \
  '^goals: refused "Docs site · running: write .*": running, but its agent ended with the session'
check 'pickup says which goal it could not carry, and why' "$pickup" \
  '^goals: refused "Release notes · built: merge it · .*": state "built" is not running'
carried="$(cat "$tmp/logs/$TODAY.md")"
check 'a carried goal keeps its first day as a field of its own, and opens its topic'"'"'s file' "$carried" \
  "^- Order export · needs you: run #41 seeder · $PR/41 · agent ae2834 · priority 2 · from 2026-10-21 · ref topics/"
check 'a goal carried before keeps the day it was first carried from' "$carried" \
  "^- Tier rows · waiting on Zoe: column order · $PR/42 · priority 1 · from 2026-10-20 · ref topics/$TODAY-topic-tier"
check 'the carried Goals lines replace the placeholder' "$carried" '^- none$' absent
check 'a goal carry refused stays in the log, marked with why' "$carried" \
  '^- Release notes · built: merge it · .* · priority p3 · from 2026-10-21 · refused: state "built" is not running'
check 'a running goal carry refused stays in the log without its agent' "$carried" \
  '^- Docs site · running: write the docs · [^·]* · priority p2 · from 2026-10-21 · refused: running, but its agent'
check 'and the ended agent is not carried' "$carried" 'ae77f1' absent
again="$(ORCHESTRATOR_DATE=$TODAY bash "$root/scripts/pickup.sh" "$tmp/logs/$TODAY.md" "$tmp/logs/$TODAY.md")"
check 'pickup carries nothing on a log of today' "$again" '^goals:' absent

long="$(ORCHESTRATOR_DATE=$TODAY bash "$root/scripts/pickup.sh" "$tmp/long.md" "$tmp/nothing.md")"
check 'pickup warns past 30 lines of Current state' "$long" '^warning: Current state is [3-9][0-9] lines, past 30'
check 'pickup starts at T1 on a log without tasks' "$long" '^next task: T1$'

waiting="$(PATH="$STUBBED" ORCHESTRATOR_DATE=$TODAY bash "$root/scripts/waiting.sh" "$tmp/logs/2026-10-21.md")"
check 'waiting lists a goal waiting on someone' "$waiting" '^- Tier rows · waiting on Zoe since 2026-10-21'
check 'deploy lists a merged PR whose steps nobody confirmed' "$waiting" \
  "^- acme/orders#41 merged 2026-10-21 · 2 steps · $PR/41$"
check 'deploy prints the steps under it' "$waiting" '^  2\. `php artisan cache:clear`$'
check 'deploy skips a merged PR without deploy steps' "$waiting" 'orders#42' absent
check 'deploy skips a PR that is not merged' "$waiting" 'orders#43' absent
check 'deploy skips a PR a log line says ran' "$waiting" 'orders#44' absent
check 'deploy counts what is left' "$waiting" '^deploy: 1 merged PRs with deploy steps nobody confirmed ran'

nogh="$(PATH=/usr/bin:/bin ORCHESTRATOR_DATE=$TODAY bash "$root/scripts/waiting.sh" "$tmp/logs/2026-10-21.md")"
check 'deploy says so without gh' "$nogh" '^deploy: gh not found, so 4 linked PRs were not checked'

G="$root/scripts/goals.sh"
glog="$tmp/goals/2026-10-23.md"
gfile="$tmp/goals/2026-10-23.goals.tsv"
mkdir -p "$tmp/goals"
sed -e 's/{{DATE}}/2026-10-23/' -e 's/{{TIME}}/09:00/' -e 's|{{RULES}}|rules|' "$root/assets/log-template.md" > "$glog"
goals() { bash "$G" "$glog" "$@" 2>&1; echo "exit $?"; }
ranked() { bash "$G" "$glog" list | sed -E 's/^- ([^·]*) · .* · priority (-?[0-9]+)( · .*)?$/\1 \2/' | paste -sd, -; }
WEB=https://github.com/acme/web
COMPARE="$WEB/compare/main...feature/x?expand=1"
RELEASE_2="open [orders]($PR/50), [web]($COMPARE) PRs"
reject() {  # <name> <wanted message> <add or set arguments>...
  local name="$1" wanted="$2"
  shift 2
  check "$name" "$(goals "$@")" "^goals\.sh: $wanted"
}
NO_TOPIC='no open topic is named "Release 2": name the goal for its topic, or record one with topics\.sh add or rename;'
reject 'add refuses a goal no open topic is named for, naming the open ones' "$NO_TOPIC open: none$" \
  add 'Release 2' --state 'needs you' --why "$RELEASE_2" --link "$WEB/issues/5"
with_topics "$glog" 'Release 2' 'Test leads' 'Band script' 'Leads follow-up' 'Order export' 'Copy fix' 'Leads later' \
  'Spec review' 'Docs site'
G_REF=" · ref topics/2026-10-23-topic"
G_FILE="$tmp/goals/refs/topics/2026-10-23-topic"

added="$(goals add 'Release 2' --state 'needs you' --why "$RELEASE_2" --link "$WEB/issues/5")"
check 'add writes a goal and prints its line, the why'"'"'s links beside its own, its topic'"'"'s file as ref' \
  "$added" "^added: - Release 2 · needs you: open \\[orders\\]\\($PR/50\\), \\[web\\]\\(.*\\) PRs · .* priority 1$G_REF"
check 'add exits 0' "$added" '^exit 0$'
reject 'add refuses a why that links the goal'"'"'s own link' \
  "why links the goal's own link, $PR/50: the name carries it" \
  add 'Dup link' --state 'needs you' --why "merge [#50]($PR/50)" --link "$PR/50"
reject 'add refuses a goal without --link; the why'"'"'s links no longer stand in' 'link is empty: pass --link' \
  add 'No link' --state 'needs you' --why "merge [#50]($PR/50)"
reject 'add refuses a why that repeats the number of its link, which the name'"'"'s label carries' \
  "why repeats the link's #50: the name's label, \"PR #50\", carries it" \
  add 'Dup number' --state 'needs you' --why 'mark #50 ready' --link "$PR/50"
check 'the goals file starts with its header' "$(head -1 "$gfile")" '^name	state	why	link	agent	priority	from	ref$'
goals add 'Test leads' --state 'needs you' --why 'merge it, Dave approved' --link "$WEB/pull/4991" >/dev/null
goals add 'Band script' --state running --why 'build the script' --link "$WEB" --agent acf8ddd7 >/dev/null
goals add 'Leads follow-up' --state 'waiting on backlog' --why 'prototype built' --link "$WEB/issues/7" >/dev/null
check 'a new goal takes the lowest priority - 1, and list orders by priority whatever the state' "$(ranked)" \
  '^Release 2 1,Test leads 0,Band script -1,Leads follow-up -2$'
same() { [ "$1" = "$2" ] && echo same || printf 'differs:\n%s\n---\n%s\n' "$1" "$2"; }
check 'the log'"'"'s Goals lines are what list prints' \
  "$(same "$(sed -n '/^\*\*Goals\*\*/,/^$/p' "$glog" | sed '1d;$d')" "$(bash "$G" "$glog" list)")" '^same$'
check 'the log'"'"'s Goals header names the file and the script' "$(cat "$glog")" \
  '^\*\*Goals\*\* \(written by goals\.sh from 2026-10-23\.goals\.tsv: change them with it, never here\)$'

before="$(cksum < "$gfile") $(cksum < "$glog")"
reject 'rejects a name of three words' 'name "Band script two" has 3 words, at most 2' \
  add 'Band script two' --state running --why "build [it]($WEB)"
reject 'rejects a stage word as the state' 'state "built" is not running, needs you or waiting on <person>' \
  add 'Order export' --state built --why "merge [#41]($PR/41)"
reject 'rejects a why over five words, link texts counted' 'why has 6 words, at most 5' \
  add 'Order export' --state 'needs you' --why "UAT checks, then [#41]($PR/41) message please"
reject 'rejects a why that shows past 40 characters, link texts counted' 'why shows 41 characters, at most 40' \
  add 'Order export' --state 'needs you' --why "merge [order-fulfillment-api-server#445]($PR/445) go"
reject 'rejects a bare URL in the why' 'why has a bare URL' add 'Order export' --state 'needs you' --why "merge $PR/41"
reject 'rejects a local path in the why' 'why names a local path, docs/builds/tier\.md' \
  add 'Order export' --state 'needs you' --why "test [#41]($PR/41) docs/builds/tier.md"
reject 'rejects a link that is not https' 'why has a link that is not \[text\]' \
  add 'Order export' --state 'needs you' --why 'merge [#41](http://example.com/41)'
reject 'rejects a goal waiting on someone with no link at all' 'link is empty' \
  add 'Tier rows' --state 'waiting on Zoe' --why 'column order'
PICK_ONLY='priority changes only when the user picks the goal in the band'
reject 'add refuses a priority: only the user'"'"'s pick raises one' "$PICK_ONLY" \
  add 'Order export' --state 'needs you' --why "merge [#41]($PR/41)" --link "$WEB/issues/14" --priority 9
reject 'and so does set' "$PICK_ONLY" set 'Leads follow-up' --priority 9
reject 'rejects the log'"'"'s field separator' 'why has "·"' \
  add 'Order export' --state 'needs you' --why "merge · [#41]($PR/41)"
reject 'rejects a line break' 'why has a tab or a line break' \
  add 'Order export' --state 'needs you' --why "merge"$'\n'"[#41]($PR/41)"
reject 'rejects a second goal of the same name, in any case' 'a goal named "release 2" is open' \
  add 'release 2' --state 'needs you' --why "merge [#50]($PR/50)" --link "$WEB/issues/5"
reject 'rejects an unknown option' 'unknown argument "--note"' add 'Order export' --state running --note x
reject 'set rejects a why that links the goal'"'"'s own link' "why links the goal's own link, $WEB/issues/7" \
  set 'Leads follow-up' --state 'needs you' --why "answer [the issue]($WEB/issues/7)"
reject 'set names the open goals when it finds none' 'no open goal named "Nope"; open: Release 2, Test leads' \
  set Nope --state running
reject 'set rejects a rename onto another goal' 'a goal named "Test leads" is open already' \
  set 'Release 2' --name 'Test leads'
reject 'rejects a running goal without the agent on it' 'state running needs --agent <id>' \
  add 'Docs page' --state running --why "write [the docs]($WEB/docs)"
reject 'set rejects clearing the agent while the goal runs' 'state running needs --agent <id>' \
  set 'Band script' --agent ''
reject 'set holds a why given without a state to the same limits' 'why has 6 words, at most 5' \
  set 'Release 2' --why 'merge it, then tell Zoe please'
TWO_STEPS="keep the one next thing; the later one goes in your notes' TODO$"
reject 'add refuses a why holding two steps joined by ";", the lost-step case of 2026-12-07' \
  "why holds two steps, at \";\": $TWO_STEPS" add 'Order export' --state 'needs you' --why 'Send Dave; push it' \
  --link "$WEB/issues/4"
reject 'add refuses two steps joined by then' 'why holds two steps, at "then"' \
  add 'Order export' --state 'needs you' --why 'check UAT, then tell Zoe' --link "$WEB/issues/4"
reject 'add refuses a step verb after a comma, a link'"'"'s text counted' 'why holds two steps, at ", DM"' \
  add 'Order export' --state 'needs you' --why "review [#41]($PR/41), DM Zoe" --link "$WEB/issues/4"
reject 'add refuses a step verb ending the why after a comma' 'why holds two steps, at ", push"' \
  add 'Order export' --state 'needs you' --why 'check after lunch, push' --link "$WEB/issues/4"
reject 'add refuses a step verb after a sentence break' 'why holds two steps, at "\. Push"' \
  add 'Order export' --state 'needs you' --why 'Send Dave. Push demographics' --link "$WEB/issues/4"
reject 'add refuses a step verb after a dash' 'why holds two steps, at "- push"' \
  add 'Order export' --state 'needs you' --why 'merge it - push after' --link "$WEB/issues/4"
reject 'add refuses a step verb after an arrow' 'why holds two steps, at "→ push"' \
  add 'Order export' --state 'needs you' --why 'fix the copy → push' --link "$WEB/issues/4"
reject 'add refuses a re- verb as the first step' 'why holds two steps, at ", push"' \
  add 'Order export' --state 'needs you' --why 're-check, push' --link "$WEB/issues/4"
reject 'and DM as the first step' 'why holds two steps, at ", merge"' \
  add 'Order export' --state 'needs you' --why 'DM Zoe, merge it' --link "$WEB/issues/4"
reject 'set refuses a why holding two steps: reading and the answer it leads to are two' \
  'why holds two steps, at ", say"' set 'Release 2' --why "read the kit, say go" --keep
check 'a refused change writes nothing' "$(cksum < "$gfile") $(cksum < "$glog")" "^$before$"
check 'takes a why of exactly 40 characters as shown' \
  "$(goals add 'Order export' --state 'needs you' --why "merge [order-fulfillment-api-server#44]($PR/44) go" \
    --link "$WEB/issues/4")" '^exit 0$'
check 'counts a why'"'"'s characters, not its bytes, under LC_ALL=C' \
  "$(LC_ALL=C bash "$G" "$glog" add 'Copy fix' --state 'needs you' \
    --why "fix [réécriture-déjà-sélectionnée]($PR/45) → go" --link "$WEB/issues/45" 2>&1; echo "exit $?")" \
  '^exit 0$'
check 'takes one step with a second object, no step verb after its comma' \
  "$(goals add 'Spec review' --state 'needs you' --why "merge [#41]($PR/41), [#42]($PR/42)" --link "$WEB/issues/6")" \
  '^exit 0$'
check 'takes one step with its channel last, and a send to two people' \
  "$(goals add 'Docs site' --state 'waiting on Zoe' --why 'ask Eve and Zoe, DM' --link "$WEB/issues/8")" \
  '^exit 0$'
check 'takes "and" between two names or nouns, a step verb among them' \
  "$(goals add 'Leads later' --state 'waiting on Zoe' --why 'fix Save and Send buttons' --link "$WEB/issues/10")" \
  '^exit 0$'
check 'takes a version and an abbreviation: no sentence break before the verb' \
  "$(goals set 'Leads later' --why 'pick v5.12.0. Push, e.g. push' --keep)" '^exit 0$'
goals drop 'Order export' > /dev/null
goals drop 'Copy fix' > /dev/null
goals drop 'Spec review' > /dev/null
goals drop 'Docs site' > /dev/null
goals drop 'Leads later' > /dev/null
page_next "$glog" 'Copy fix'
check 'takes a state then one step: a step verb after a comma is a second step only after another' \
  "$(goals add 'Copy fix' --state 'needs you' --why 'copy approved, merge it' --link "$WEB/issues/9")" \
  '^exit 0$'
goals drop 'Copy fix' > /dev/null
check 'set takes a new name and why while the state and priority stay, and the new name'"'"'s topic file' \
  "$(goals set 'Leads follow-up' --name 'Leads later' --why 'prototype liked: plan it' --keep)" \
  "^set: - Leads later · waiting on backlog: prototype liked: plan it · $WEB/issues/7 · priority -2$G_REF-leads-later"
goals set 'Leads later' --name 'Leads follow-up' --why 'prototype built' --keep > /dev/null

set_out="$(goals set 'test leads' --state 'waiting on Dave' --why "re-review [#4992]($WEB/pull/4992)" --keep)"
check 'set changes the fields given and keeps the link, a second PR linked in the why' "$set_out" \
  "^set: - Test leads · waiting on Dave: re-review \\[#4992\\]\\($WEB/pull/4992\\) · $WEB/pull/4991 · priority 0$G_REF"
check 'set clears the agent once the goal stops running' "$(goals set 'Band script' --state 'needs you')" \
  "^set: - Band script · needs you: build the script · $WEB · priority -1$G_REF-band-script\\.md$"
KEEP_REFUSED="why changes, but its link, $WEB/issues/5, and 📄 topics/2026-10-23-topic-release-2\\.md still open the"
KEEP_REFUSED+=' old step: give --link or --ref for the new one, or --keep if they still lead to it$'
reject 'set refuses a new why while the link and 📄 still open the old step, naming both' "$KEEP_REFUSED" \
  set 'Release 2' --why 'merge both PRs'
reject 'a new state does not stand in for them' "$KEEP_REFUSED" set 'Release 2' --state 'waiting on Zoe' --why 'review'
check 'set takes a new why with --keep, which keeps both' "$(goals set 'Release 2' --why 'merge both PRs' --keep)" \
  "^set: - Release 2 · needs you: merge both PRs · $WEB/issues/5 · priority 1$G_REF-release-2\\.md$"
check 'or with the new step'"'"'s link' "$(goals set 'Release 2' --why 'merge the PR' --link "$PR/51")" \
  "^set: - Release 2 · needs you: merge the PR · $PR/51 · priority 1$G_REF-release-2\\.md$"
check 'or its 📄' "$(goals set 'Release 2' --why 'read the topic' --ref '')" '^exit 0$'
check 'a why given as it is needs none of them' "$(goals set 'Release 2' --why 'read the topic' --state 'needs you')" \
  '^exit 0$'
reject 'add takes no --keep: a new goal has no old step' 'add takes no --keep' \
  add 'Order export' --state 'needs you' --why 'merge it' --link "$PR/41" --keep
check 'pick gives the goal the highest priority + 1' "$(goals pick 'band script')" \
  "^picked: - Band script · needs you: build the script · $WEB · priority 2$G_REF-band-script\\.md$"
check 'so it leads the list, every other goal keeping its number' "$(ranked)" \
  '^Band script 2,Release 2 1,Test leads 0,Leads follow-up -2$'
check 'a pick of the goal alone on top changes nothing' "$(goals pick 'Band script'; cksum < "$gfile")" \
  "^on top already: - Band script .* · priority 2"
reject 'pick names the open goals when it finds none' 'no open goal named "Nope"; open: Release 2' pick Nope
page_next "$glog" 'Copy fix'
goals add 'Copy fix' --state 'needs you' --why 'fix the copy' --link "$WEB/issues/45" > /dev/null
check 'a goal added after a pick still goes last' "$(ranked)" \
  '^Band script 2,Release 2 1,Test leads 0,Leads follow-up -2,Copy fix -3$'
goals drop 'Copy fix' > /dev/null
goals set 'Release 2' --why "$RELEASE_2" --link "$WEB/issues/5" > /dev/null
reject 'set rejects running again without the agent on it now' 'state running needs --agent <id>' \
  set 'Band script' --state running
page_next "$glog" 'Spec review'
goals add 'Spec review' --state 'needs you' --why "review [#60]($PR/60)" --link "$WEB/issues/16" --agent ab12 > /dev/null
reject 'set rejects moving into running with an agent from before' 'state running needs --agent <id>' \
  set 'Spec review' --state running
goals drop 'Spec review' > /dev/null
check 'drop says what it dropped' "$(goals drop 'Band script')" '^dropped: Band script$'
check 'drop removes the goal from the file and the log' "$(cat "$glog" "$gfile")" 'Band script' absent

closing="$(bash "$G" "$glog" closing)"
R2_NEEDS="^- \\[issue #5: Release 2\\]\\($WEB/issues/5\\): open \\[orders\\]\\($PR/50\\), \\[web\\]\\(.*\\) PRs"
check 'closing lists every goal that needs you: its name linked to its link, then its why with its own links' \
  "$closing" "$R2_NEEDS · "
check 'and a 📄 linking the file the band opens by its absolute path' \
  "$closing" "$R2_NEEDS · \\[📄\\]\\($G_FILE-release-2\\.md\\)$"
check 'closing heads the list with Needs you' "$closing" '^\*\*Needs you:\*\*$'
check 'closing leaves out goals that do not need you' "$closing" '^- (Test leads|Leads follow-up):' absent
check 'closing names the first goal in band order as Next when none is picked' "$closing" \
  "^Next: \\[issue #5: Release 2\\]\\($WEB/issues/5\\) — open \\[orders\\]"
check 'closing prints the same lines every time' "$(same "$(bash "$G" "$glog" closing)" "$closing")" '^same$'
page_next "$glog" 'Order export'
goals add 'Order export' --state 'needs you' --why "run [#41]($PR/41) seeder" --link "$WEB/issues/14" > /dev/null
ORDER_NEXT="^Next: \\[issue #14: Order export\\]\\($WEB/issues/14\\) — run \\[#41\\]\\($PR/41\\) seeder"
check 'closing names a picked goal that needs you as Next' "$(bash "$G" "$glog" closing 'Order export')" \
  "$ORDER_NEXT · \\[📄\\]\\($G_FILE-order-export\\.md\\)$"
check 'closing takes the picked goal as the prompt line names it' \
  "$(bash "$G" "$glog" closing 'Picked goal: Order export')" '^Next: \[issue #14: Order export\]'
check 'closing takes "none" or a goal no longer open as no pick' \
  "$(bash "$G" "$glog" closing none; bash "$G" "$glog" closing 'Closed goal')" '^Next: \[(issue #14: Order|PR #4991: Test|issue #7: Leads)' absent
check 'closing passes over a picked goal waiting on someone, to the first that needs you' \
  "$(bash "$G" "$glog" closing 'Leads follow-up')" '^Next: \[issue #5: Release 2\]'
goals add 'Docs site' --state running --why 'write the docs' --link "$WEB/docs" --agent ad0c5e > /dev/null
check 'closing passes over a picked goal an agent is running, to the first that needs you' \
  "$(bash "$G" "$glog" closing 'Docs site')" '^Next: \[issue #5: Release 2\]'
goals set 'Release 2' --state 'waiting on QA' > /dev/null
check 'closing passes over a picked goal once it waits on someone, to the first that needs you below others' \
  "$(bash "$G" "$glog" closing 'Release 2')" '^Next: \[issue #14: Order export\]'
goals drop 'Order export' > /dev/null
goals pick 'Docs site' > /dev/null
check 'closing says nothing needs you when nothing does' "$(bash "$G" "$glog" closing)" '^Needs you: nothing\.$'
check 'with nothing needing you, Next is the first goal in band order' "$(bash "$G" "$glog" closing)" \
  '^Next: \[Docs site\]'
check 'closing sets Needs you, Running and Next apart with blank lines' "$(same "$(bash "$G" "$glog" closing)" \
  "$(printf 'Needs you: nothing.\n\nRunning: Docs site\n\nNext: [Docs site](%s/docs) — write the docs · [📄](%s)' \
    "$WEB" "$G_FILE-docs-site.md")")" \
  '^same$'
check 'with nothing needing you, a waiting pick still gives way to the first other in band order' \
  "$(bash "$G" "$glog" closing 'Release 2')" '^Next: \[Docs site\]'
check 'with nothing needing you, a running pick gives way to the first other in band order' \
  "$(bash "$G" "$glog" closing 'Docs site')" '^Next: \[issue #5: Release 2\]'
for name in 'Release 2' 'Test leads' 'Leads follow-up'; do goals drop "$name" > /dev/null; done
check 'closing names a running picked goal when no other is open' "$(bash "$G" "$glog" closing 'Docs site')" \
  '^Next: \[Docs site\]'
goals drop 'Docs site' > /dev/null
check 'closing says so when no goal is open' "$(bash "$G" "$glog" closing)" '^Next: nothing open\.$'
check 'a log without goals renders the placeholder' "$(cat "$glog")" '^- none$'

printf 'Order export\tneeds you\n' > "$gfile"
check 'a goals file edited by hand is refused, not read' "$(goals list)" 'does not start with the header goals.sh writes'

mkdir -p "$tmp/refgoals/refs" "$tmp/outside"
flog="$tmp/refgoals/2026-10-26.md"
FREFS="$tmp/refgoals/refs"
QS='2026-10-26-questions-leads delivery 1.md'
QS_REF="questions/$QS"
mkdir -p "$tmp/refgoals/templates" && cp "$root"/assets/ref-templates/*.md "$tmp/refgoals/templates/"
day_log() { sed -e "s/{{DATE}}/$1/" -e 's/{{TIME}}/09:00/' -e 's|{{RULES}}|rules|' "$root/assets/log-template.md"; }
day_log 2026-10-26 > "$flog"
fgoals() { bash "$G" "$flog" "$@" 2>&1; }
mkdir -p "$FREFS/questions" "$FREFS/runbooks" "$FREFS/older"
printf 'Q1\n' > "$FREFS/$QS_REF"
printf 'x\n' > "$tmp/outside/secret.md"
ln -s "$tmp/outside/secret.md" "$FREFS/secret.md"
ln -s "$FREFS" "$tmp/refs-link"
with_topics "$flog" 'Leads follow-up' 'Tier rows' 'Old notes'
F_TOPIC=topics/2026-10-26-topic-leads-follow-up.md
fgoals add 'Leads follow-up' --state 'needs you' --why 'answer 3 delivery 1 Qs' --link "$WEB/issues/8" >/dev/null
check 'set attaches a ref to an open goal by its name, found in its kind'"'"'s folder, its state and why as they were' \
  "$(fgoals set 'Leads follow-up' --ref "$QS")" \
  "^set: - Leads follow-up · needs you: answer 3 delivery 1 Qs · $WEB/issues/8 · priority 1 · ref $QS_REF$"
QS_LINK="\\[📄\\]\\($FREFS/questions/2026-10-26-questions-leads%20delivery%201\\.md\\)"
check 'closing links the goal'"'"'s own ref, not its topic'"'"'s file, by its absolute path, spaces encoded' \
  "$(fgoals closing)" "^- \\[issue #8: Leads follow-up\\]\\($WEB/issues/8\\): answer 3 delivery 1 Qs · $QS_LINK$"
check 'the goals file keeps the ref in a column of its own' "$(tail -1 "$tmp/refgoals/2026-10-26.goals.tsv")" \
  "	1		$QS_REF$"
check 'set takes an absolute path in the folder, and keeps its path there' \
  "$(fgoals set 'Leads follow-up' --ref "$FREFS/$QS_REF")" " · ref $QS_REF$"
check 'and a path in the folder' "$(fgoals set 'Leads follow-up' --ref "$QS_REF")" " · ref $QS_REF$"
check 'set takes a ref through a references folder that is a symbolic link' \
  "$(ORCHESTRATOR_REFS="$tmp/refs-link/" bash "$G" "$flog" set 'Leads follow-up' --ref "$QS" 2>&1)" " · ref $QS_REF$"
ref_sums="$(cksum < "$tmp/refgoals/2026-10-26.goals.tsv") $(cksum < "$flog")"
check 'set refuses a ref that climbs out of the references folder' \
  "$(fgoals set 'Leads follow-up' --ref ../../outside/secret.md)" \
  '^goals\.sh: ref "\.\./\.\./outside/secret\.md" leads outside the references folder'
check 'set refuses a ref whose symbolic link leads out of the folder' \
  "$(fgoals set 'Leads follow-up' --ref secret.md)" '^goals\.sh: ref "secret\.md" leads outside the references folder'
check 'set refuses a ref to no file' "$(fgoals set 'Leads follow-up' --ref gone.md)" \
  '^goals\.sh: ref "gone\.md" is no file in the references folder, .*: write it there first$'
check 'a refused ref writes nothing' \
  "$(cksum < "$tmp/refgoals/2026-10-26.goals.tsv") $(cksum < "$flog")" "^$ref_sums$"
check 'set --ref "" takes the ref off: the goal opens its topic'"'"'s file' "$(fgoals set 'Leads follow-up' --ref '')" \
  " · priority 1 · ref $F_TOPIC$"
check 'so does --ref of a topic'"'"'s file by its name, even another'"'"'s' \
  "$(fgoals set 'Leads follow-up' --ref 2026-10-26-topic-tier-rows.md)" " · priority 1 · ref $F_TOPIC$"
fgoals set 'Leads follow-up' --ref "$QS" > /dev/null
cp "$tmp/refgoals/2026-10-26.goals.tsv" "$tmp/refgoals/one-step.tsv"
awk -F '\t' -v OFS='\t' '$1 == "Leads follow-up" { $3 = "answer it, then plan" } { print }' \
  "$tmp/refgoals/one-step.tsv" > "$tmp/refgoals/2026-10-26.goals.tsv"
day_log 2026-10-27 > "$tmp/refgoals/2026-10-27.md"
carried_list="$(bash "$G" "$tmp/refgoals/2026-10-27.md" carry "$flog"; bash "$G" "$tmp/refgoals/2026-10-27.md" list)"
mv "$tmp/refgoals/one-step.tsv" "$tmp/refgoals/2026-10-26.goals.tsv"
check 'carry takes a goal with its ref to the next day' "$carried_list" \
  " · priority 1 · from 2026-10-26 · ref $QS_REF$"
check 'carry takes a why holding two steps as written: only add and set refuse one' "$carried_list" \
  '^- Leads follow-up · needs you: answer it, then plan · '
check 'set without --why leaves a carried two-step why alone: only a why being written is checked' \
  "$(bash "$G" "$tmp/refgoals/2026-10-27.md" set 'Leads follow-up' --state 'needs you' 2>&1)" \
  '^set: - Leads follow-up · needs you: answer it, then plan · '
mv "$FREFS/$QS_REF" "$tmp/outside/"
check 'closing runs on after the ref'"'"'s file is gone' "$(fgoals closing)" \
  "^Next: \\[issue #8: Leads follow-up\\]\\($WEB/issues/8\\) — answer 3 delivery 1 Qs · $QS_LINK$"
check 'set of any field drops a ref whose file is gone, and says so' \
  "$(fgoals set 'Leads follow-up' --state 'needs you')" \
  "^goals: Leads follow-up: ref \"$QS_REF\" dropped, as it is no file in the references folder now$"
check 'and writes the goal with its topic'"'"'s file instead' "$(bash "$G" "$flog" list)" " · priority 1 · ref $F_TOPIC$"
printf 'x\n' > "$FREFS/2026-10-26 leads notes.md"
check 'set refuses a ref whose name says no kind' "$(fgoals set 'Leads follow-up' --ref '2026-10-26 leads notes.md')" \
  '^goals\.sh: ref "2026-10-26 leads notes\.md": name it YYYY-MM-DD-<kind>-<topic>\.md, the kind a template in '
printf 'x\n' > "$FREFS/2026-10-26-findings-cache.md"
check 'set refuses a kinded file outside its kind'"'"'s folder, saying where it goes' \
  "$(fgoals set 'Leads follow-up' --ref 2026-10-26-findings-cache.md)" \
  "^goals\\.sh: ref \"2026-10-26-findings-cache\\.md\": a findings file goes in its kind's folder, $FREFS/findings: move"
printf 'x\n' > "$FREFS/older/2026-10-20-r2-notes.md"
check 'a file of older/, from before kinds, is taken as it is' \
  "$(fgoals set 'Leads follow-up' --ref older/2026-10-20-r2-notes.md)" ' · ref older/2026-10-20-r2-notes\.md$'
mkdir -p "$FREFS/releases" "$FREFS/release-plans"
printf '# v1.0.0\n\n## What'"'"'s Changed\n\n- Tier rows by @zoe in #4\n' \
  > "$FREFS/releases/2026-10-26-release-orders-v1.md"
check 'so is the file topics.sh writes for a release' \
  "$(fgoals set 'Leads follow-up' --ref releases/2026-10-26-release-orders-v1.md)" \
  ' · ref releases/2026-10-26-release-orders-v1\.md$'
printf '# Release 3: go\n\n## Do\n\n1. Tag it.\n' > "$FREFS/release-plans/2026-10-26-release-r3.md"
check 'a release plan sits apart, in release-plans/' "$(fgoals set 'Leads follow-up' --ref 2026-10-26-release-r3.md)" \
  ' · ref release-plans/2026-10-26-release-r3\.md$'
printf 'x\n' > "$FREFS/runbooks/2026-10-26-runbook-cache.md"
check 'a kind without a template is taken on first use, and tracked' \
  "$(fgoals set 'Leads follow-up' --ref 2026-10-26-runbook-cache.md)" \
  "^goals: new kind runbook: first use, tracked in $tmp/refgoals/templates/new-kinds\.md$"
check 'new-kinds.md names the kind, its file and the day' "$(cat "$tmp/refgoals/templates/new-kinds.md")" \
  '^- runbook · runbooks/2026-10-26-runbook-cache\.md · 2026-10-26$'
check 'the same file again is no second use' "$(fgoals set 'Leads follow-up' --ref 2026-10-26-runbook-cache.md)" \
  'new kind' absent
printf 'x\n' > "$FREFS/runbooks/2026-10-27-runbook-queue.md"
kind_sums="$(cksum < "$tmp/refgoals/templates/new-kinds.md") $(cksum < "$flog")"
check 'a second file of a new kind is refused until its template exists' \
  "$(fgoals set 'Leads follow-up' --ref 2026-10-27-runbook-queue.md)" \
  '^goals\.sh: second runbook ref: write .*/templates/runbook\.md from runbooks/2026-10-26-runbook-cache\.md first$'
check 'a refused kind writes nothing' \
  "$(cksum < "$tmp/refgoals/templates/new-kinds.md") $(cksum < "$flog")" "^$kind_sums$"
cp "$root/assets/ref-templates/steps.md" "$tmp/refgoals/templates/runbook.md"
check 'and taken once it does' "$(fgoals set 'Leads follow-up' --ref 2026-10-27-runbook-queue.md)" \
  ' · ref runbooks/2026-10-27-runbook-queue\.md$'
fgoals set 'Leads follow-up' --ref '' > /dev/null
day_log 2026-10-28 > "$tmp/refgoals/2026-10-28.md"
carried="$(bash "$G" "$tmp/refgoals/2026-10-28.md" carry "$tmp/refgoals/2026-10-27.md")"
check 'carry takes a goal whose ref is gone without the ref, and says so' "$carried" \
  "^goals: Leads follow-up: ref \"$QS_REF\" dropped"
check 'and carries the goal itself' "$carried" '^goals: carried 1 from 2026-10-27$'
check 'its line opens its topic'"'"'s file instead' "$(bash "$G" "$tmp/refgoals/2026-10-28.md" list)" \
  " · from 2026-10-26 · ref $F_TOPIC$"
day_log 2026-10-29 > "$tmp/refgoals/2026-10-29.md"
printf 'name\tstate\twhy\tlink\tagent\tpriority\tfrom\nTier rows\twaiting on Zoe\tcolumn order\t%s\t\tp2\t\n' \
  "$WEB/issues/9" > "$tmp/refgoals/2026-10-29.goals.tsv"
check 'reads a goals file written before the ref column' "$(bash "$G" "$tmp/refgoals/2026-10-29.md" list)" \
  '^- Tier rows · waiting on Zoe: column order'
check 'and numbers a priority written as p1, p2 or p3' "$(bash "$G" "$tmp/refgoals/2026-10-29.md" list)" \
  ' · priority 1$'
bash "$G" "$tmp/refgoals/2026-10-29.md" set 'Tier rows' --keep > /dev/null
check 'and gives it the ref column with its next change' "$(head -1 "$tmp/refgoals/2026-10-29.goals.tsv")" \
  '	from	ref$'
day_log 2026-10-30 > "$tmp/refgoals/2026-10-30.md"
{ printf 'name\tstate\twhy\tlink\tagent\tpriority\tfrom\tref\n'
  printf 'Old notes\twaiting on Zoe\tread the notes\t%s\t\tp2\t\t%s\n' "$WEB/issues/10" '2026-10-26 leads notes.md'
} > "$tmp/refgoals/2026-10-30.goals.tsv"
check 'a ref named before kinds is kept through any other change' \
  "$(bash "$G" "$tmp/refgoals/2026-10-30.md" set 'Old notes' --keep 2>&1)" ' · ref 2026-10-26 leads notes\.md$'

mkdir -p "$tmp/onename/refs" "$tmp/onename/templates" && cp "$root"/assets/ref-templates/*.md "$tmp/onename/templates/"
olog="$tmp/onename/2026-11-03.md"
OREFS="$tmp/onename/refs"
day_log 2026-11-03 > "$olog"
ogoals() { bash "$G" "$olog" "$@" 2>&1; }
otopics() { bash "$root/scripts/topics.sh" "$olog" "$@" 2>&1; }
DRAFTS="$OREFS/topics/2026-11-03-topic-draft-prs.md"
DRAFT_NOTES="$tmp/onename/notes/2026-11-03-topic-draft-prs.md"
next_line() { todo "$DRAFT_NOTES" "$1"; }
otopics add 'Draft PRs' >/dev/null
check 'a goal that needs you, with no ref of its own, is refused while the TODO of its notes names no step of yours' \
  "$(ogoals add 'Draft PRs' --state 'needs you' --why 'say go' --link "$WEB/issues/20")" \
  "^goals\\.sh: needs you with no ref of its own, and its notes, $DRAFT_NOTES, have no \"\\*\\*Next:\\*\\* you"
next_line 'waiting on Dave — review the drafts'
check 'or names someone else next' \
  "$(ogoals add 'Draft PRs' --state 'needs you' --why 'say go' --link "$WEB/issues/20")" 'have no "\*\*Next:\*\* you'
check 'a goal waiting on someone opens its topic'"'"'s page whatever that TODO says' \
  "$(ogoals add 'Draft PRs' --state 'waiting on Dave' --why 'review the drafts' --link "$WEB/issues/20")" \
  ' · priority 1 · ref topics/2026-11-03-topic-draft-prs\.md$'
next_line 'you — say go and an agent opens both drafts'
page_next "$olog" 'Draft PRs'
check 'and needs you once that TODO and the page name the user next' \
  "$(ogoals set 'Draft PRs' --state 'needs you' --why 'say go' --keep)" \
  '^set: .* · ref topics/2026-11-03-topic-draft-prs\.md$'
check 'closing links the topic'"'"'s page when the goal has no ref of its own' "$(ogoals closing)" \
  "^- \\[issue #20: Draft PRs\\]\\(.*\\): say go · \\[📄\\]\\($DRAFTS\\)$"
printf '# Draft PRs\n\n## TODO\n\n**Next:** you — say go\n\n1. Say go: an agent opens\n   both\n   as drafts.\n' \
  > "$DRAFT_NOTES"
DRAFT_SAY='the two branches wait for your go before an agent opens them as drafts'
check 'the notes are the coordinator'"'"'s: a step over two lines there refuses neither the goal nor a status' \
  "$(ogoals set 'Draft PRs' --why 'say go now' --keep
  otopics status 'Draft PRs' --via Doc --link "$DOCS" --say "$DRAFT_SAY")" '^status: Draft PRs · Doc 2026-11-03: '
check 'and the page the goal opens holds its seven lists, nothing of the notes' \
  "$(grep -c -e '^## ' -e 'Say go' "$DRAFTS")" '^7$'

DECISION=2026-11-03-decision-drafts.md
D_REF="decisions/$DECISION"
mkdir -p "$OREFS/decisions"
ref_sums="$(cksum < "$tmp/onename/2026-11-03.goals.tsv")"
printf '# Draft PRs: open both (3 Nov)\n\nSay go and both open.\n\n## Open\n\n1. Lead scoring.\n' > "$OREFS/$D_REF"
check '--ref refuses a file with text between its title and first heading, naming the line' \
  "$(ogoals set 'Draft PRs' --ref "$DECISION")" \
  "^goals\\.sh: ref \"$D_REF\": line 3, \"Say go and both open\\.\", sits between the title and the first heading"
printf '# Draft PRs: open both (3 Nov)\n\n## Open\n\n1. Lead scoring: subscribers\n   see scores\n   once it ships.\n' \
  > "$OREFS/$D_REF"
check '--ref refuses a file with a numbered item over two lines' "$(ogoals set 'Draft PRs' --ref "$DECISION")" \
  "^goals\\.sh: ref \"$D_REF\": item 1 \\(line 5\\) under \"## Open\" runs 3 lines, at most two"
check 'a refused ref writes nothing' "$(cksum < "$tmp/onename/2026-11-03.goals.tsv")" "^$ref_sums$"
printf '# Draft PRs: open both (3 Nov)\n\n## Open\n\n1. Run:\n\n```bash\ngit push\ngh pr create\n```\n\n2. Tell me.\n' \
  > "$OREFS/$D_REF"
check 'a fenced block under an item is not counted' "$(ogoals set 'Draft PRs' --ref "$DECISION")" " · ref $D_REF$"
mkdir -p "$OREFS/findings"
NOTES="$OREFS/findings/2026-11-03-findings-drafts.md"
printf '# Draft PRs: notes (3 Nov)\n\n## Open\n\n1. See [the call](%s).\n' "$DECISION" > "$NOTES"
check '--ref refuses a link to another kind'"'"'s file by its bare name, naming the link to write' \
  "$(ogoals set 'Draft PRs' --ref "$NOTES")" \
  "^goals\\.sh: ref \"findings/2026-11-03-findings-drafts\\.md\": line 5 links \"$DECISION\", no file from its"
check 'the link to write starting from its folder' "$(ogoals set 'Draft PRs' --ref "$NOTES")" \
  "no file from its folder: link it as \\.\\./decisions/$DECISION$"
printf '# Draft PRs: notes (3 Nov)\n\n## Open\n\n1. See [gone](../../work/gone.md).\n' > "$NOTES"
check 'and a link that leads to no file at all' "$(ogoals set 'Draft PRs' --ref "$NOTES")" \
  'line 5 links "\.\./\.\./work/gone\.md", which leads to no file: fix the link or take it out$'
printf '# Draft PRs: notes (3 Nov)\n\n## Open\n\n1. See [the call](../decisions/%s#open), [web](https://x.y/z).\n' \
  "$DECISION" > "$NOTES"
printf '\n```text\n[a draft link](nowhere.md)\n```\n' >> "$NOTES"
check 'it takes a link up out of its folder, a URL, and a fenced block'"'"'s text as it is' \
  "$(ogoals set 'Draft PRs' --ref "$NOTES")" ' · ref findings/2026-11-03-findings-drafts\.md$'
check 'a ref a goal takes lists itself under its page'"'"'s files, by its title and kind, for the user' "$(cat "$DRAFTS")" \
  '^2\. \[Draft PRs: notes \(3 Nov\)\]\(\.\./findings/2026-11-03-findings-drafts\.md\) · Findings · for you$'
check 'and the one the goal pointed to before stays listed' "$(cat "$DRAFTS")" \
  '^1\. \[Draft PRs: open both \(3 Nov\)\]\(\.\./decisions/2026-11-03-decision-drafts\.md\) · Decision · for you$'
printf '# Draft PRs: more (3 Nov)\n\n## Open\n\n1. One more.\n' > "$OREFS/findings/2026-11-03-findings-more.md"
printf 'By hand.\n' >> "$DRAFTS"
check 'what topics.sh says beyond listing the ref reaches the goal'"'"'s output: here, a page changed by hand' \
  "$(ogoals set 'Draft PRs' --ref 2026-11-03-findings-more.md)" '^page: Draft PRs was changed by hand: that text is'
check 'a goal that stops needing the user takes its steps off the page' \
  "$(ogoals set 'Draft PRs' --state 'waiting on Dave' --why 'review the drafts' --keep)" \
  '^next cleared: Draft PRs · 1 taken off$'
check 'so the page says there is nothing to do' "$(grep -A2 '^## What you do next$' "$DRAFTS")" '^Nothing right now\.$'
check 'needs you is refused while the page lists nothing for the user to do' \
  "$(ogoals set 'Draft PRs' --state 'needs you' --why 'say go now' --keep)" \
  '^goals\.sh: needs you, and its page lists nothing for you to do: say what first, topics\.sh ".*" next add "Draft PRs"'
otopics next add 'Draft PRs' --do review --link "$PR/61" --say 'Both drafts' >/dev/null
check 'and taken once it does' "$(ogoals set 'Draft PRs' --state 'needs you' --why 'say go now' --keep)" '^set: '
check 'thread --page built writes the thread'"'"'s lines as the page'"'"'s last reply' \
  "$(ogoals thread add 'Draft PRs' --re '10:00 open them' --say 'Both are open as drafts.' \
    --say "Draft PR [#61]($PR/61)" --page built; sed -n '/^## Last reply$/,/^## Drafts/p' "$DRAFTS")" \
  "^\\*\\*Built\\*\\*, 3 Nov · draft PR \\[orders#61\\]\\($PR/61\\)$"
check 'a reply the page refuses leaves the thread unwritten' \
  "$(ogoals thread append 'Draft PRs' --re 'Draft PRs' --say 'Not mine.' --page answered; ogoals thread list)" \
  'Not mine' absent
check 'the none thread has no page' "$(ogoals thread add none --re '10:05 hi' --say 'Hello.' --page answered)" \
  '^goals\.sh: --page records a topic.s last reply: the none thread has no topic$'
check 'every ref template the coordinator starts from keeps that shape' "$(. "$root/scripts/ref-shape.sh"
  for f in "$root"/assets/ref-templates/*.md; do
    [ "${f##*/}" = README.md ] || [ "${f##*/}" = project.md ] || ref_shape "$f" "${f##*/}"
  done)" '^$'

otopics add 'Lead alerts' >/dev/null
check 'a goal named in another case than its topic is refused, with the topic'"'"'s spelling' \
  "$(ogoals add 'lead alerts' --state 'waiting on Zoe' --why 'review it' --link "$WEB/issues/21")" \
  '^goals\.sh: name "lead alerts" is written differently from its topic.s, "Lead alerts": one name, one spelling$'
ogoals add 'Lead alerts' --state 'waiting on Zoe' --why 'review it' --link "$WEB/issues/21" >/dev/null
check 'set refuses a new name no open topic has' "$(ogoals set 'Lead alerts' --name 'Alerts')" \
  '^goals\.sh: no open topic is named "Alerts"'
check 'topics.sh rename gives the topic a new name and keeps its file' "$(otopics rename 'Lead alerts' 'Alerts')" \
  '^renamed: Lead alerts → Alerts · topics/2026-11-03-topic-lead-alerts\.md$'
check 'which shows it as its title' "$(head -1 "$OREFS/topics/2026-11-03-topic-lead-alerts.md")" '^# Alerts$'
check 'and so do its notes' "$(head -1 "$tmp/onename/notes/2026-11-03-topic-lead-alerts.md")" '^# Alerts$'
check 'and on the topics list' "$(cat "$OREFS/topics.md")" \
  '^2\. \[Alerts\]\(topics/2026-11-03-topic-lead-alerts\.md\) · '
check 'then the goal takes the name, and the same file' "$(ogoals set 'Lead alerts' --name 'Alerts')" \
  '^set: - Alerts · waiting on Zoe: review it · .* · ref topics/2026-11-03-topic-lead-alerts\.md$'
check 'rename refuses a name taken, any case' "$(otopics rename 'Alerts' 'draft prs')" \
  '^topics\.sh: a topic titled "Draft PRs" exists: one title, one topic$'
check 'rename holds the new name to a title'"'"'s shape' "$(otopics rename 'Alerts' 'Lead alerts now')" \
  'has 3 words, at most 2'
check 'rename refuses a topic it does not know' "$(otopics rename 'Nope' 'Yes')" '^topics\.sh: no topic titled "Nope"'
otopics close 'Alerts' >/dev/null
day_log 2026-11-04 > "$tmp/onename/2026-11-04.md"
check 'carry refuses a goal whose topic is no longer open, and keeps it in the log' \
  "$(bash "$G" "$tmp/onename/2026-11-04.md" carry "$olog" 2>&1)" \
  '^goals: refused "Alerts · waiting on Zoe: review it · .*": no open topic is named "Alerts"'
printf '# Draft PRs\n\n## TODO\n\n**Next:** you — say go again\n' > "$DRAFTS"
check 'a topic file written over a page that has its notes is kept as a copy beside them' "$(otopics render)" \
  "^page: Draft PRs was changed by hand: that text is kept in $tmp/onename/notes/2026-11-03-topic-draft-prs\\.by-hand-"
check 'the notes stay as they were, and the page is its three lists again' "$(cat "$DRAFT_NOTES" "$DRAFTS")" \
  'say go again' absent

mkdir -p "$tmp/reply"
rlog="$tmp/reply/2026-10-26.md"
rgoals_file="$tmp/reply/2026-10-26.goals.tsv"
rthreads="$tmp/reply/2026-10-26.threads.tsv"
sed -e 's/{{DATE}}/2026-10-26/' -e 's/{{TIME}}/09:00/' -e 's|{{RULES}}|rules|' "$root/assets/log-template.md" > "$rlog"
rgoals() { bash "$G" "$rlog" "$@" 2>&1; }
rthread() { rgoals thread "$@"; }
rreply() { rgoals reply "$@"; }
agents() {  # <worker status>...: the band's agents file, the coordinator's own row running first
  {
    printf 'id\ttype\tdescription\tstatus\n'
    printf 'c1\tcoordinator:coordinator\tcoordinator\trunning\n'
    for status in "$@"; do printf 'w-%s\tcoordinator:worker\tW1 Release 2\t%s\n' "$status" "$status"; done
  } > "$tmp/reply/.agents.tsv"
}
block_of() { awk -F '\t' -v name="$2" '$1 == "thread" { on = ($2 == name) } on' "$1"; }
ASKED='> **You, 09:05:** is Release 2 on UAT?'
mkdir -p "$tmp/reply/refs" "$tmp/reply/templates" && cp "$root/assets/ref-templates/draft.md" "$tmp/reply/templates/"
with_topics "$rlog" 'Release 2' 'Band width' 'Proxy mode' 'Docs site' 'Test leads' 'Erin note'
R2_TOPIC="$tmp/reply/refs/topics/2026-10-26-topic-release-2.md"
R2_NOTES="$tmp/reply/notes/2026-10-26-topic-release-2.md"
QA_STEP=$'1. In #qa-requests, paste:\n\n```text\nQA Request: Release 2 is on UAT.\n```'
todo "$R2_NOTES" 'you — post the QA Request' "$QA_STEP"
rgoals add 'Release 2' --state 'needs you' --why "post QA Request in [Slack]($WEB/issues/1)" --link "$WEB/issues/11" \
  >/dev/null
rgoals add 'Band width' --state 'needs you' --why 'check the band top line' --link "$WEB" >/dev/null
rgoals add 'Proxy mode' --state running --why 'build proxy mode' --link "$WEB/pull/9" --agent ad47b6 >/dev/null
rgoals add 'Docs site' --state running --why 'write the docs' --link "$WEB/docs" --agent ae77f1 >/dev/null
rgoals add 'Test leads' --state 'waiting on Dave' --why 're-approve it' --link "$WEB/pull/4991" >/dev/null
BAND_TOPIC="$tmp/reply/refs/topics/2026-10-26-topic-band-width.md"
NEEDS_RUNNING="**Needs you:**
- [issue #11: Release 2]($WEB/issues/11): post QA Request in [Slack]($WEB/issues/1) · [📄]($R2_TOPIC)
- [Band width]($WEB): check the band top line · [📄]($BAND_TOPIC)

Running: Proxy mode · Docs site
"
BLOCK="$NEEDS_RUNNING
Next: [issue #11: Release 2]($WEB/issues/11) — post QA Request in [Slack]($WEB/issues/1) · [📄]($R2_TOPIC)"
PICKED_BLOCK="$NEEDS_RUNNING
Next: [Band width]($WEB) — check the band top line · [📄]($BAND_TOPIC)"

check 'reply with no thread yet is the block alone' "$(same "$(rreply)" "$BLOCK")" '^same$'
check 'thread add takes an open topic in any case, under its title' \
  "$(rthread add 'release 2' --re '09:05 is Release 2 on UAT?' --say 'Release 2 is on UAT.')" \
  '^added thread: Release 2$'
check 'thread add refuses a second thread of one topic' "$(rthread add 'Release 2' --re '09:06 and?' --say 'Again.')" \
  '^goals\.sh: thread "Release 2" is open: replace its lines with thread edit$'
check 'thread add refuses a name that is no open topic, naming the open ones' \
  "$(rthread add 'Tier rows' --re '09:06 and?' --say 'Done.')" \
  '^goals\.sh: no open topic is named "Tier rows": a thread is an open topic.s, or none; open: Release 2, Band width'
check 'thread add refuses a thread without --re' "$(rthread add 'Band width' --say 'Done.')" \
  '^goals\.sh: thread add needs --re: "HH:MM <the user.s words>" it answers, or the goal a worker.s result moved'
check 'thread add refuses a thread without a line' "$(rthread add 'Band width' --re '09:06 and?' --say '')" \
  '^goals\.sh: thread add needs --say: at least one line'
check 'thread add refuses a heading line: the script draws one per thread' \
  "$(rthread add 'Band width' --re '09:06 and?' --say 'Fits.' --say '## Band')" \
  '^goals\.sh: line "## Band" is a heading: the reply heads each thread itself; write it without the #$'
FENCE=$'```bash\n# run it\ngit pull\n```'
check 'a # line inside a fenced block is no heading' \
  "$(rthread add 'Band width' --re '09:07 the command?' --say "$FENCE")" '^added thread: Band width$'
check 'thread add takes none, for words no topic covers' \
  "$(rthread add NONE --re '09:08 how was the day?' --say 'Quiet.')" '^added thread: none$'
check 'thread list names each thread, whether you have seen it, what it answers, then its lines' "$(rthread list)" \
  "^- Band width · unseen · \\*\\*You, 09:07:\\*\\* the command\\?$"
THREADS="### Release 2

$ASKED

Release 2 is on UAT.

### Band width

> **You, 09:07:** the command?

$FENCE

### Other

> **You, 09:08:** how was the day?

Quiet."
state_sums="$(cksum < "$rlog") $(cksum < "$rgoals_file") $(cksum < "$rthreads")"
plain="$(rreply)"
check 'with no agents file, reply is every thread in the order added, each under its heading, then the block' \
  "$(same "$plain" "$(printf '%s\n\n%s' "$THREADS" "$BLOCK")")" '^same$'
check 'reply prints the same bytes for the same files' "$(same "$(rreply)" "$plain")" '^same$'
check 'closing prints the same block' "$(same "$(rgoals closing)" "$BLOCK")" '^same$'
check 'reply writes what it printed beside the log, for the band to check' \
  "$(same "$plain" "$(cat "$tmp/reply/2026-10-26.reply.md")")" '^same$'
check 'reply changes neither the goals, the log nor the threads' \
  "$(cksum < "$rlog") $(cksum < "$rgoals_file") $(cksum < "$rthreads")" "^$state_sums$"
check 'the picked goal is Next when it needs you' \
  "$(same "$(rreply --picked 'Picked goal: Band width' | sed -n '/^\*\*Needs you:\*\*$/,$p')" "$PICKED_BLOCK")" \
  '^same$'
check 'reply refuses another argument' "$(rreply --topic none)" \
  '^goals\.sh: unknown argument "--topic": use --picked or --status$'
agents
check 'the coordinator'"'"'s own row is no worker: the reply is still every thread and the block' \
  "$(same "$(rreply)" "$plain")" '^same$'
agents completed failed killed
check 'nor is a worker that finished' "$(same "$(rreply)" "$plain")" '^same$'
agents idle
check 'nor one idle, its turn over' "$(same "$(rreply)" "$plain")" '^same$'

band_rows="$(block_of "$rthreads" 'Band width')"
check 'thread edit refuses to replace lines you have not seen' \
  "$(rthread edit 'Release 2' --re '09:10 and the seeder?' --say 'Seeder ran.')" \
  '^goals\.sh: thread "Release 2" holds lines you have not seen: add yours with thread append, or pass --drop-unseen'
check 'thread remove too' "$(rthread remove 'Release 2')" \
  '^goals\.sh: thread "Release 2" holds lines you have not seen: add yours with thread append, or pass --drop-unseen'
check 'and both write nothing' "$(rthread list | grep -c '^- ')" '^3$'
rgoals shown t >/dev/null && rgoals seen t >/dev/null
check 'once you have seen it, thread edit takes the thread in any case' \
  "$(rthread edit 'RELEASE 2' --re '09:10 and the seeder?' --say 'Seeder ran.' --say '> Hi Dave, it ran.' \
    --say 'Tell me when Dave answers.')" '^edited thread: Release 2$'
check 'thread edit leaves every other thread as it was' "$(same "$(block_of "$rthreads" 'Band width')" "$band_rows")" \
  '^same$'
check 'and its thread in its place' "$(awk -F '\t' '$1 == "thread" { print $2 }' "$rthreads" | paste -sd, -)" \
  '^Release 2,Band width,none$'
EDITED='### Release 2

> **You, 09:10:** and the seeder?

Seeder ran.

> Hi Dave, it ran.

Tell me when Dave answers.

### Band width'
check 'a line after a quote is its own paragraph, and the next thread starts under its own heading' \
  "$(same "$(rreply | head -11)" "$EDITED")" '^same$'
check 'thread edit refuses a thread not open, naming the open ones' \
  "$(rthread edit 'Proxy mode' --re '09:11 and?' --say 'Done.')" \
  '^goals\.sh: no thread "Proxy mode"; open: Release 2, Band width, none$'
check 'thread edit refuses without --re, as each change answers something' \
  "$(rthread edit 'Band width' --say 'Done.')" '^goals\.sh: thread edit needs --re'
check 'thread edit replaces lines you have not seen only with --drop-unseen' \
  "$(rthread edit 'Release 2' --re '09:10 and the seeder?' --say 'Seeder ran.' --say '> Hi Dave, it ran.' \
    --say 'Tell me when Dave answers.' --drop-unseen)" '^edited thread: Release 2$'
check 'thread remove drops that thread alone' "$(rthread remove 'none')" '^removed thread: none$'
check 'and leaves the others' "$(rthread list | grep '^- ' | cut -d' ' -f2-3 | paste -sd, -)" '^Release 2,Band width$'
check 'and the reply no longer shows it' "$(rreply)" '^### Other$' absent
rthread add none --re '09:08 how was the day?' --say 'Quiet.' >/dev/null
check 'thread remove refuses a thread not open' "$(rthread remove 'Proxy mode')" \
  '^goals\.sh: no thread "Proxy mode"; open: Release 2, Band width, none$'
check 'thread remove drops one you have not seen only with --drop-unseen' \
  "$(rthread remove none --drop-unseen; rthread add none --re '09:08 how was the day?' --say 'Quiet.')" \
  '^removed thread: none$'
check 'thread append adds what a turn answers to a thread, all you have not seen kept' \
  "$(rthread append 'NONE' --re '09:09 and lunch?' --say 'Lunch at 12.')" '^appended to thread: none$'
APPENDED='### Other

> **You, 09:08:** how was the day?

Quiet.

> **You, 09:09:** and lunch?

Lunch at 12.'
check 'each part of a thread under the words it answers' \
  "$(same "$(rreply | sed -n '/^### Other$/,/^Lunch at 12\.$/p')" "$APPENDED")" '^same$'
check 'thread list shows the parts' "$(rthread list | sed -n '/^- none/,$p')" '^  > \*\*You, 09:09:\*\* and lunch\?$'
check 'thread append refuses a thread not open' "$(rthread append 'Proxy mode' --re '09:11 and?' --say 'Done.')" \
  '^goals\.sh: no thread "Proxy mode"; open: Release 2, Band width, none$'
check 'and one without --re or a line' "$(rthread append none --re '09:11 and?')" \
  '^goals\.sh: thread append needs --say: at least one line'
check 'thread refuses another subcommand' "$(rthread show 'Release 2')" \
  '^goals\.sh: thread takes add, edit, append, remove or list'
check 'reply refuses --say: lines go in a thread' "$(rreply --say 'Done.')" \
  '^goals\.sh: reply takes no --say: put the lines in their thread with thread add, edit or append, then reply$'
check 'and --re: each thread quotes what it answers' "$(rreply --re '09:05 and?')" \
  '^goals\.sh: reply takes no --re: put the lines in their thread with thread add, edit or append, then reply$'

rreply >/dev/null && rgoals shown t >/dev/null && rgoals seen t >/dev/null
agents running
check 'while a worker runs and you have seen every thread, reply refuses: nothing changed' "$(rreply)" \
  '^goals\.sh: nothing to send: you have seen every thread as it stands; add to the thread this answers first$'
rthread edit 'Band width' --re '09:12 and the band?' --say 'Top line fits.' >/dev/null
PARTIAL="### Band width

> **You, 09:12:** and the band?

Top line fits.

$BLOCK"
check 'while a worker runs, reply is the thread that changed, no other, then the goals block' \
  "$(same "$(rreply)" "$PARTIAL")" '^same$'
check 'and writes that beside the log' "$(same "$PARTIAL" "$(cat "$tmp/reply/2026-10-26.reply.md")")" '^same$'
rthread append none --re '09:13 lunch?' --say 'Yes.' >/dev/null
check 'a thread not seen yet comes again with the next change, in the order added' \
  "$(rreply | grep '^### ' | paste -sd, -)" '^### Band width,### Other$'
rgoals shown t >/dev/null && rgoals seen u >/dev/null
check 'a reply shown here and a message in another session leave them unseen' \
  "$(rreply | grep '^### ' | paste -sd, -)" '^### Band width,### Other$'
rgoals shown t >/dev/null
rthread append none --re '09:14 and now?' --say 'Still yes.' >/dev/null
rgoals seen t >/dev/null
check 'a thread added to after the reply showed it stays unseen, whole' \
  "$(rreply | grep -cE '^(Yes|Still yes)\.$')" '^2$'
check 'the version shown is seen' "$(rreply)" '^### Band width$' absent
rgoals shown t >/dev/null && rgoals seen t >/dev/null
agents waiting
check 'a worker waiting counts as running' "$(rreply)" '^goals\.sh: nothing to send'
agents pending
check 'so does one pending' "$(rreply)" '^goals\.sh: nothing to send'
rthread remove 'Band width' >/dev/null
rthread add 'Band width' --re '09:12 and the band?' --say 'Top line fits.' >/dev/null
check 'a thread removed and added again is new, though its words were seen' "$(same "$(rreply)" "$PARTIAL")" '^same$'
rgoals shown t >/dev/null && rgoals seen t >/dev/null
STATUS="| Goal | State |
|---|---|
| Release 2 | needs you: post QA Request in [Slack]($WEB/issues/1) |
| Band width | needs you: check the band top line |
| Proxy mode | running: build proxy mode |
| Docs site | running: write the docs |
| Test leads | waiting on Dave: re-approve it |"
check 'reply --status with every thread seen is every open goal, then the block, even while a worker runs' \
  "$(same "$(rreply --status)" "$(printf '%s\n\n%s' "$STATUS" "$BLOCK")")" '^same$'
rthread append none --re '09:15 and coffee?' --say 'Coffee at 3.' >/dev/null
UNSEEN_THREAD='### Other

> **You, 09:08:** how was the day?

Quiet.

> **You, 09:09:** and lunch?

Lunch at 12.

> **You, 09:13:** lunch?

Yes.

> **You, 09:14:** and now?

Still yes.

> **You, 09:15:** and coffee?

Coffee at 3.'
check 'reply --status is every open goal, then the threads not seen yet, whole, no seen one, then the block' \
  "$(same "$(rreply --status)" "$(printf '%s\n\n%s\n\n%s' "$STATUS" "$UNSEEN_THREAD" "$BLOCK")")" '^same$'
rgoals shown t >/dev/null && rgoals seen t >/dev/null
check 'once that reply is seen, reply --status prints none of its threads again' \
  "$(rreply --status | grep -c '^### ')" '^0$'
agents running
printf 'reply\t11:00\tTier rows\t\nsay\tFiled under a topic.\ndelivered\ncarried\t10:00\tnone\nfrom\t2026-10-25\n' \
  >> "$tmp/reply/2026-10-26.replies.tsv"
check 'rows an earlier version wrote to the replies file change nothing' "$(rreply)" '^goals\.sh: nothing to send'
rm "$tmp/reply/.agents.tsv"
check 'shown and seen take the session'"'"'s id' "$(rgoals seen)" '^goals\.sh: seen takes the session'"'"'s id$'
check 'delivered is no command: only what you saw counts' "$(rgoals delivered)" \
  '^goals\.sh: unknown command "delivered"$'

mkdir -p "$tmp/icon/refs/topics"
ilog="$tmp/icon/2026-10-26.md"
sed -e 's/{{DATE}}/2026-10-26/' -e 's/{{TIME}}/09:00/' -e 's|{{RULES}}|rules|' "$root/assets/log-template.md" > "$ilog"
igoals() { bash "$G" "$ilog" "$@" 2>&1; }
IFILE="$tmp/icon/refs/topics/2026-10-26-topic-lead-comments.md"
ISPACED="$tmp/icon/refs/topics/2026-10-26-topic-lead notes.md"
printf '# Lead comments\n' > "$IFILE"
printf '# Lead notes\n' > "$ISPACED"
IDIR="$tmp/icon/other dir/p (1).md"
mkdir -p "$tmp/icon/other dir" && printf '# Other\n' > "$IDIR"
igoals thread add none --re '10:54 where is the topic?' --say "Backticked: 📄 \`$IFILE\`" --say "Bare: 📄 $IFILE." \
  --say '📄 topics/2026-10-26-topic-lead-comments.md' --say "📄 \`$ISPACED\`" --say "Linked: [📄]($IFILE)" \
  --say '📄 `topics/gone.md`, 📄 topics and 📄 alone' --say "📄 /api/v2/leads and 📄 $tmp/icon/gone.md" \
  --say "Spaced: 📄 $IDIR" --say "Backticked: 📄 \`$IDIR\`" --say "Code: \`📄 $IFILE\`" --say "    📄 $IFILE" \
  --say $'```text\n📄 '"$IFILE"$'\n```' >/dev/null
ICON="[📄]($IFILE) \`$IFILE\`"
ICONS="### Other

> **You, 10:54:** where is the topic?

Backticked: $ICON

Bare: $ICON.

$ICON

[📄](${ISPACED// /%20}) \`$ISPACED\`

Linked: [📄]($IFILE)

📄 \`topics/gone.md\`, 📄 topics and 📄 alone

📄 /api/v2/leads and 📄 $tmp/icon/gone.md

Spaced: 📄 $IDIR

Backticked: [📄](${IDIR// /%20}) \`$IDIR\`

Code: \`📄 $IFILE\`

    📄 $IFILE

\`\`\`text
📄 $IFILE
\`\`\`"
check 'a 📄 beside a file, backticked, bare or in the references folder, links it and keeps the path as text; no other' \
  "$(same "$(igoals reply | sed -n '/^### Other$/,/^```$/p')" "$ICONS")" '^same$'
igoals thread append none --re '10:55 and again?' --say "Here: 📄 $IFILE" >/dev/null
check 'reply --status links it too' "$(igoals reply --status)" "^Here: \\[📄\\]\\($IFILE\\) \`$IFILE\`$"
check 'and the thread keeps the line as it was written' "$(igoals thread list)" "^  Here: 📄 $IFILE$"

mkdir -p "$tmp/carry"
c1="$tmp/carry/2026-10-28.md"
c2="$tmp/carry/2026-10-29.md"
day_log 2026-10-28 > "$c1"
day_log 2026-10-29 > "$c2"
cgoals() { bash "$G" "$1" "${@:2}" 2>&1; }
with_topics "$c1" 'Release 2' 'Docs site' 'Tier rows' 'Old export'
cgoals "$c1" thread add 'Release 2' --re '16:04 is *Tier* merged?' --say 'Merged.' >/dev/null
cgoals "$c1" thread add 'Docs site' --re '16:05 docs?' --say 'Written.' >/dev/null
cgoals "$c1" reply >/dev/null && cgoals "$c1" shown s >/dev/null && cgoals "$c1" seen s >/dev/null
cgoals "$c1" thread add 'Tier rows' --re '16:07 columns?' --say 'Zoe has them.' >/dev/null
cgoals "$c1" thread add 'Old export' --re '16:08 old export?' --say 'Gone.' >/dev/null
cgoals "$c1" thread add none --re '16:09 how was the day?' --say 'Quiet.' >/dev/null
for title in 'Docs site' 'Old export'; do bash "$root/scripts/topics.sh" "$c1" close "$title" >/dev/null; done
check 'carry takes the open topics'"'"' threads, and the ones you have not seen, and names those it leaves' \
  "$(cgoals "$c2" carry "$c1")" '^goals: carried 0 from 2026-10-28; threads: 4 carried, left: Docs site$'
check 'in the order added' "$(awk -F '\t' '$1 == "thread" { print $2 }' "$tmp/carry/2026-10-29.threads.tsv" \
  | paste -sd, -)" '^Release 2,Tier rows,Old export,none$'
CARRIED='### Release 2

> **You, 2026-10-28 16:04:** is *Tier* merged?

Merged.'
check 'each under the day it was asked' "$(same "$(cgoals "$c2" reply | head -5)" "$CARRIED")" '^same$'
printf 'id\ttype\tdescription\tstatus\nw1\tcoordinator:worker\tW1\trunning\n' > "$tmp/carry/.agents.tsv"
check 'while a worker runs, the next day reprints none you saw' "$(cgoals "$c2" reply | grep '^### ' | paste -sd, -)" \
  '^### Tier rows,### Old export,### Other$'
cgoals "$c2" carry "$c1" >/dev/null
check 'once' "$(grep -c '^thread' "$tmp/carry/2026-10-29.threads.tsv")" '^4$'

SEND_REFUSED='^goals\.sh: why names a send, "%s": put the text on its page first, topics\.sh ".*" draft add "Erin note"'
SEND_REFUSED+=' --for <person> --say <line>\.\.\., or a command fenced under its step in .*/notes/2026-10-26-topic-erin-note\.md$'
check 'add refuses a needs-you send while the TODO of its notes holds no text to paste, naming the word' \
  "$(rgoals add 'Erin note' --state 'needs you' --why 'DM Erin the questions' --link "$WEB/issues/12")" \
  "$(printf "$SEND_REFUSED" DM)"
check 'a send word inside another word is no send' \
  "$(rgoals add 'Erin note' --state 'needs you' --why 'tasks posted, check them' --link "$WEB/issues/12")" '^added:'
check 'set refuses a why that names a send while that TODO holds no text' \
  "$(rgoals set 'Erin note' --why 'ask Erin for access')" "$(printf "$SEND_REFUSED" ask)"
check 'a send whose text is fenced under a step of that TODO is taken, and opens the topic'"'"'s page' "$(rgoals list)" \
  '^- Release 2 · needs you: post QA Request .* · ref topics/2026-10-26-topic-release-2\.md$'
check 'a waiting goal may name a send: the other person moves' \
  "$(rgoals set 'Erin note' --state 'waiting on Erin' --why 'reply on access' --keep)" '^set:'
printf '# Erin: access (26 Oct)\n\n## Do\n\n1. Ask Erin.\n' > "$tmp/reply/refs/2026-10-26-draft-erin.md"
check 'a draft is refused as a ref: it lives on the topic'"'"'s page' \
  "$(rgoals set 'Erin note' --state 'needs you' --why 'DM Erin the questions' --ref 2026-10-26-draft-erin.md)" \
  '^goals\.sh: ref "2026-10-26-draft-erin\.md": a draft goes on its topic.s page, not a file: topics\.sh ".*" draft add'
printf '# Erin: access (26 Oct)\n\n## Steps\n\n1. Run it.\n' > "$tmp/reply/refs/2026-10-26-steps-erin.md"
check 'so are steps' "$(rgoals set 'Erin note' --ref 2026-10-26-steps-erin.md)" \
  'a steps goes in the TODO of its topic.s notes'
mkdir -p "$tmp/reply/refs/findings"
printf '# Access: what Erin has (26 Oct)\n\n## What differs\n\n1. No UAT login.\n' \
  > "$tmp/reply/refs/findings/2026-10-26-findings-erin.md"
page_next "$rlog" 'Erin note'
check 'a send with a ref to read, a report, is taken' \
  "$(rgoals set 'Erin note' --state 'needs you' --why 'DM Erin the questions' --ref 2026-10-26-findings-erin.md)" \
  ' · ref findings/2026-10-26-findings-erin\.md$'
check 'draft is no goals.sh command: a draft lives on its topic'"'"'s page' "$(rgoals draft list)" \
  '^goals\.sh: unknown command "draft"$'
check 'closing quotes nothing and names no recipient' "$(rgoals closing)" '^>|Written for' absent
rgoals drop 'Erin note' >/dev/null
dlog="$tmp/reply/2026-10-27.md"
sed -e 's/{{DATE}}/2026-10-27/' -e 's/{{TIME}}/09:00/' -e 's|{{RULES}}|rules|' "$root/assets/log-template.md" > "$dlog"
todo "$R2_NOTES" 'you — post the QA Request' '1. Post it.'
check 'carry marks a send whose text left the TODO of its notes refused, for the pickup to fix' \
  "$(bash "$G" "$dlog" carry "$rlog" 2>&1)" \
  '^goals: refused "Release 2 · needs you: post QA Request.*": why names a send, "post"'

printf -- '- Old export · needs you: check it · docs/old.md · refused: "docs/old.md" is not a link\n' > "$tmp/refused"
sed -i.bak "/^- Release 2 ·/r $tmp/refused" "$rlog" && rm "$rlog.bak"
check 'reply refuses while a refused line is left, as closing does' "$(rreply)" \
  '^goals\.sh: refused goals would be missing from these lines; fix each with set or drop: Old export$'

mkdir -p "$tmp/import"
ilog="$tmp/import/2026-10-23.md"
{
  printf '# Orchestrator log 2026-10-23\n\n## Current state\n\nUpdated 10:18\n\n'
  printf '**Goals** (two words · state: why · link · agent id · p1|p2|p3)\n'
  printf -- '- Band script · running: fix import before rollout · %s · agent acf8ddd7 · p2\n' "$WEB"
  printf -- '- Release 2 · needs you: mark [#453](%s/pull/453), [#4992](%s/pull/4992) ready · %s/pull/453 · p2\n' \
    "$WEB" "$WEB" "$WEB"
  printf -- '- Test leads · needs you: merge [#4991](%s/pull/4991), Dave approved · %s/pull/4991 · p2\n' "$WEB" "$WEB"
  printf -- '- Monitoring cut · needs you: read explainer, say create · %s/issues/2 · p2\n' "$WEB"
  printf -- '- Leads follow-up · waiting on backlog: prototype built · %s/issues/7 · p3\n' "$WEB"
  printf -- '- Old export · needs you: check it · docs/builds/old.md\n'
  printf '(from 2026-10-22)\n\n**Builds**\n- none\n'
} > "$ilog"
igoals() { bash "$G" "$ilog" "$@" 2>&1; echo "exit $?"; }
untouched="$(cksum < "$ilog")"
with_topics "$ilog" 'Band script' 'Release 2' 'Test leads' 'Monitoring cut' 'Leads follow-up' 'Tier rows'
untouched="$untouched $(cksum < "$ilog")"
never="$(igoals add 'Docs site' --state running --why "write [it]($WEB)"; igoals closing; igoals render)"
check 'a log whose Goals lines were never imported refuses every other command' "$never" \
  '^goals\.sh: 2026-10-23\.md has Goals lines and no goals file yet: run goals\.sh .* import .* first$'
check 'add, closing and render each refuse' "$(printf '%s\n' "$never" | grep -c 'no goals file yet')" '^3$'
check 'and leaves the log as it was' "$(cksum < "$ilog") $(cksum < "$ilog")" "^$untouched$"
imported="$(igoals import "$ilog")"
check 'import takes each line that fits the schema' "$imported" \
  '^goals: imported 4 from 2026-10-23\.md; refused 2, kept in the log'"'"'s Goals lines'
check 'import drops a why link that repeats the goal'"'"'s own link, and says so' "$imported" \
  '^goals: Release 2: the why.s link to the goal.s own link dropped; the name carries it$'
check 'and keeps the why'"'"'s other link' "$(bash "$G" "$ilog" list)" \
  "^- Release 2 · needs you: mark #453, \\[#4992\\]\\($WEB/pull/4992\\) ready · $WEB/pull/453 · priority 4 · "
check 'import refuses a field it cannot place' "$imported" \
  '^goals: refused "Old export · needs you: check it · docs/builds/old\.md": "docs/builds/old\.md" is not a link'
check 'import says what it skipped that is no goal line' "$imported" '^goals: skipped "\(from 2026-10-22\)"'
check 'import writes the goals it took to the file' "$(cut -f1 "$tmp/import/2026-10-23.goals.tsv" | paste -sd, -)" \
  '^name,Release 2,Test leads,Monitoring cut,Leads follow-up$'
check 'numbering p1 to p3 in the order the band showed them: state, then p1 first, then the order added' \
  "$(cut -f6 "$tmp/import/2026-10-23.goals.tsv" | paste -sd, -)" '^priority,4,3,2,1$'
check 'a running line imported is refused without its agent, which ended with the session' "$(cat "$ilog")" \
  '^- Band script · running: fix import before rollout · [^·]* · priority p2 · refused: running, but its agent ended'
check 'closing refuses while a refused line is left' "$(igoals closing)" \
  '^goals\.sh: refused goals would be missing from these lines; fix each with set or drop: Band script, Old export'
check 'set keeps a refused running line running only with the agent on it now' \
  "$(igoals set 'Band script' --why "fix [import]($WEB/pull/8)")" '^goals\.sh: state running needs --agent <id>'
check 'set moves a refused line into the file once it fits, keeping its other fields' \
  "$(igoals set 'Band script' --why "fix [import]($WEB/pull/8)" --agent ae77f1)" \
  "^set: - Band script · running: .* · agent ae77f1 · priority 0 · ref topics/2026-10-23-topic-band-script\\.md$"
check 'drop removes a refused line' "$(igoals drop 'Old export'; grep -c 'Old export' "$ilog")" '^0$'
check 'closing runs once no refused line is left' "$(igoals closing)" \
  "^Next: \[PR #453: Release 2\]\($WEB/pull/453\) — mark "
check 'the log keeps no refused line once all are fixed' "$(cat "$ilog")" 'refused:' absent
check 'a second import adds nothing' "$(igoals import "$ilog")" '^goals: imported 0 from 2026-10-23\.md$'

nlog="$tmp/import/2026-10-24.md"
sed -e 's/{{DATE}}/2026-10-24/' -e 's/{{TIME}}/09:00/' -e 's|{{RULES}}|rules|' "$root/assets/log-template.md" > "$nlog"
printf '# Orchestrator log 2026-10-20\n\n## Current state\n\n**Goals**\n' > "$tmp/import/2026-10-20.md"
printf -- '- Tier rows · waiting on Zoe: column order · %s\n' "$WEB/issues/9" >> "$tmp/import/2026-10-20.md"
check 'carry imports the lines of a day without a goals file' \
  "$(bash "$G" "$nlog" carry "$tmp/import/2026-10-20.md")" '^goals: carried 1 from 2026-10-20$'
check 'each with the day it came from' "$(bash "$G" "$nlog" list)" \
  "^- Tier rows · waiting on Zoe: column order · $WEB/issues/9 · priority 1 · from 2026-10-20 · ref topics/2026-10-23-"

mkdir -p "$tmp/site/_nuxt/pages" "$tmp/site/_nuxt/@vite" "$tmp/site/_nuxt/deps"
printf '<script type="module" src="/_nuxt/@vite/client"></script><script src="/_nuxt/entry.js"></script>
<script src="https://cdn.example.com/x.js"></script><script src="//cdn.example.com/y.js"></script>' \
  > "$tmp/site/index.html"
printf '<script type="module" src="/_nuxt/entry.js"></script>' > "$tmp/site/login"
printf 'export {}' > "$tmp/site/_nuxt/@vite/client"
printf 'import "/_nuxt/app.vue";\nconst r = [() => import("/_nuxt/pages/vendors.vue?macro=true")];\nfetch(`/api/x`);' \
  > "$tmp/site/_nuxt/entry.js"
printf "import { h } from '/_nuxt/deps/vue.js?v=1';" > "$tmp/site/_nuxt/app.vue"
printf 'import "/_nuxt/entry.js";' > "$tmp/site/_nuxt/pages/vendors.vue"
printf 'export const h = 1' > "$tmp/site/_nuxt/deps/vue.js"
port="$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')"
python3 -m http.server "$port" --bind 127.0.0.1 --directory "$tmp/site" > "$tmp/http.log" 2>&1 &
server=$!
disown "$server"
for _ in $(seq 1 50); do
  curl -s -o /dev/null "http://127.0.0.1:$port/" && break
  python3 -c 'import time; time.sleep(0.1)'
done
seen="$(wc -l < "$tmp/http.log")"
warm="$(bash "$root/scripts/warm-dev-server.sh" "http://127.0.0.1:$port" / /login)"
requests="$(tail -n +$((seen + 1)) "$tmp/http.log" | grep -oE '"GET [^ ]+' | sed 's/^"GET //' | sort | uniq -c \
  | sed -E 's/^ +//')"
check 'warm reports what it requested' "$warm" '^warmed 2 pages and 5 modules in [0-9]+ s$'
check 'warm requests a dynamically imported page once' "$requests" '^1 /_nuxt/pages/vendors\.vue\?macro=true$'
check 'warm requests a pre-bundled dependency once' "$requests" '^1 /_nuxt/deps/vue\.js\?v=1$'
check 'warm requests a module two pages import once' "$requests" '^1 /_nuxt/entry\.js$'
check 'warm leaves other origins and the API alone' "$requests" 'cdn|/api/' absent
capped="$(WARM_MAX_MODULES=2 bash "$root/scripts/warm-dev-server.sh" "http://127.0.0.1:$port" /)"
check 'warm stops at its module cap' "$capped" '^warmed 1 pages and 2 modules in [0-9]+ s \(stopped at 2 modules\)$'

opened="$(cd "$tmp/workspace" && PATH="$STUBBED" ORCHESTRATOR_BUILDS="$tmp/logs/builds" \
  bash "$root/scripts/open-log.sh" "$tmp/workspace" "$tmp/logs" 2>&1)"
check 'open-log names the references folder, <logs>/refs by default' "$opened" "^refs: $tmp/logs/refs$"
check 'and makes it' "$([ -d "$tmp/logs/refs" ] && echo made)" '^made$'
check 'open-log names the templates folder, <logs>/templates' "$opened" "^templates: $tmp/logs/templates$"
check 'and the work folder, <logs>/work' "$opened" "^work: $tmp/logs/work$"
check 'and copies every kind template into it' \
  "$(diff -r "$root/assets/ref-templates" "$tmp/logs/templates" > /dev/null && echo copied)" '^copied$'
printf 'Mine.\n' > "$tmp/logs/templates/draft.md"
check 'open-log runs pickup on the shown log' "$opened" '^next task: T[0-9]+$'
check 'open-log runs waiting on the shown log' "$opened" '^deploy: '
check 'open-log asks about no learnings' "$opened" 'learnings' absent
check 'open-log carries the shown day'"'"'s goals into the new log' "$opened" "^goals: carried 2 from $TODAY; refused 2"
check 'a refused goal is carried on as refused, never lost' "$(cat "$tmp/logs/$(date +%F).md")" \
  '^- Release notes · built: merge it · .* · refused: state "built"'
check 'the new log carries them with their first day' "$(cat "$tmp/logs/$(date +%F).md")" \
  "^- Order export · needs you: run .* · priority 2 · from 2026-10-21 · ref topics/$TODAY-topic-order-export\\.md$"
check 'the new log names the coordinator agent'"'"'s rules' "$(cat "$tmp/logs/$(date +%F).md")" \
  '^Rules: .*/agents/coordinator\.md, and the additions'
for command in end handoff switch causes; do
  check "the $command command has the coordinator's rules" \
    "$([ -s "$root/skills/$command/coordinator.md" ] && echo has)" '^has$'
done
check 'the agent definitions and the coordinator rules carry no skill variable' \
  "$(grep -l '\${' "$root"/agents/*.md "$root"/skills/*/coordinator.md 2>/dev/null; echo end)" '^end$'
check 'open-log prints the topics list beside the references' "$opened" "^topics: $tmp/logs/refs/topics\.md$"
check 'and writes the two lists the band opens' "$(ls "$tmp/logs/refs")" '^releases\.md$'
check 'open-log takes the references folder from ORCHESTRATOR_REFS' \
  "$(cd "$tmp/workspace" && PATH="$STUBBED" ORCHESTRATOR_REFS="$tmp/refs" \
    bash "$root/scripts/open-log.sh" "$tmp/workspace" "$tmp/logs" 2>&1)" "^refs: $tmp/refs$"
check 'open-log moves nothing while no dated file sits at the top of the references folder' "$opened" '^refs: moved' \
  absent
olddir="$tmp/old-layout"
mkdir -p "$olddir/templates" && cp "$root"/assets/ref-templates/*.md "$olddir/templates/"
day_log 2026-10-21 > "$olddir/2026-10-21.md"
bash "$root/scripts/topics.sh" "$olddir/2026-10-21.md" add 'Old layout' >/dev/null
todo "$olddir/notes/2026-10-21-topic-old-layout.md" 'you — read the notes'
page_next "$olddir/2026-10-21.md" 'Old layout'
bash "$G" "$olddir/2026-10-21.md" add 'Old layout' --state 'needs you' --why 'read the notes' --link "$WEB/issues/30" \
  >/dev/null
rm "$olddir/refs/topics/2026-10-21-topic-old-layout.md" "$olddir/notes/2026-10-21-topic-old-layout.md"
printf '# Old layout\n\n## TODO\n\n**Next:** you — read the notes\n\n## Tickets and PRs\n\nRecorded 2026-10-21\n' \
  > "$olddir/refs/2026-10-21-topic-old-layout.md"
sed 's|topics/2026-10-21|2026-10-21|' "$olddir/2026-10-21.goals.tsv" > "$olddir/goals.new"
mv "$olddir/goals.new" "$olddir/2026-10-21.goals.tsv"
oldopened="$(cd "$tmp/workspace" && PATH="$STUBBED" bash "$root/scripts/open-log.sh" "$tmp/workspace" "$olddir" 2>&1)"
check 'open-log moves a references folder written before the kind folders into them' "$oldopened" \
  '^refs: moved 1 dated files into their kind folders · links: 0 rewritten in 0 files · Ref statuses: 0 · goal refs: 1'
check 'before it carries the goals: one that needs you carries, opening its topic'"'"'s page in topics/' \
  "$(cat "$olddir/$(date +%F).md")" '^- Old layout · needs you: read the notes · .* · ref topics/2026-10-21-topic-old-'
check 'and keeps the moves in the work folder' "$(cat "$olddir/work/$(date +%F)-refs-folders.txt")" \
  '^moved: 2026-10-21-topic-old-layout\.md → topics/2026-10-21-topic-old-layout\.md$'
check 'the file it moved, a topic'"'"'s from before pages, gives the topic its notes' \
  "$(cat "$olddir/notes/2026-10-21-topic-old-layout.md")" '^\*\*Next:\*\* you — read the notes$'

check 'open-log prints that no additions of the user are set, last' "$(printf '%s\n' "$opened" | tail -1)" \
  "^additions: none at $tmp/logs/additions/start\.md$"
mkdir -p "$tmp/logs/additions"
printf '## My own\n\nThe user is Zoe.\n' > "$tmp/logs/additions/start.md"
real_today="$(date +%F)"
printf '# Coordinator inbox\n\n## 09:00 · brave-otter · Order export (abc123def)\n- Result: read\n' \
  > "$tmp/logs/$real_today-inbox.md"
printf '\n## 11:00 · calm-heron · Tier rows (def456ghi)\n- Result: new\n' >> "$tmp/logs/$real_today-inbox.md"
printf '\nSession: quick-fox (other sessions SendMessage this name) · Inbox read through 10:00\n' \
  >> "$tmp/logs/$real_today.md"
reopened="$(cd "$tmp/workspace" && PATH="$STUBBED" bash "$root/scripts/open-log.sh" "$tmp/workspace" "$tmp/logs" 2>&1)"
check 'open-log prints the inbox entries since the log read through it' "$reopened" \
  "^inbox: $tmp/logs/$real_today-inbox\.md · entries from 10:00"
check 'and each entry after that' "$reopened" '^## 11:00 · calm-heron · Tier rows \(def456ghi\)$'
check 'but none before it' "$reopened" 'brave-otter' absent
check 'open-log never overwrites a template the user edited' "$(cat "$tmp/logs/templates/draft.md")" '^Mine\.$'
check 'open-log prints the start additions under a line naming them' "$reopened" \
  "^additions: $tmp/logs/additions/start\.md · the user's own part of /coordinator:start"
check 'and the additions whole, last' "$(printf '%s\n' "$reopened" | tail -1)" '^The user is Zoe\.$'
late="$tmp/late"
mkdir -p "$late"
day_log 2026-10-20 | sed 's/^Updated 09:00$/Updated 17:00 · closed by \/coordinator:end/' > "$late/2026-10-20.md"
printf '# Coordinator inbox\n\n## 16:00 · s1 · Order export (abc)\n- Result: told live\n' > "$late/2026-10-20-inbox.md"
printf '\n## 18:00 · s2 · Tier rows (def)\n- Result: after the close\n' >> "$late/2026-10-20-inbox.md"
printf '# Coordinator inbox\n\n## 09:00 · s3 · Docs site\n- Result: on a day with no log\n' > "$late/2026-10-21-inbox.md"
printf '# Coordinator inbox\n\n## 09:00 · s0 · Old one\n- Result: before the last log\n' > "$late/2026-10-19-inbox.md"
lopened="$(cd "$tmp/workspace" && PATH="$STUBBED" bash "$root/scripts/open-log.sh" "$tmp/workspace" "$late" 2>&1)"
check 'a new day'"'"'s start prints the tells told after the last log closed, which nothing took' "$lopened" \
  "^inbox: $late/2026-10-20-inbox\.md · entries from 17:00, never taken that day"
check 'and each of them' "$lopened" '^## 18:00 · s2 · Tier rows \(def\)$'
check 'but none told before the close, which reached the coordinator' "$lopened" 's1 · Order export' absent
check 'and every tell of a day with no log' "$lopened" '^## 09:00 · s3 · Docs site$'
check 'but none of a day before the last log' "$lopened" 'Old one' absent
lreopened="$(cd "$tmp/workspace" && PATH="$STUBBED" bash "$root/scripts/open-log.sh" "$tmp/workspace" "$late" 2>&1)"
check 'and only once: a second start that day prints them no more' "$lreopened" 's2 · Tier rows' absent

A="$root/scripts/additions.sh"
check 'additions names the file it would read for a command' "$(bash "$A" "$tmp/logs" end)" \
  "^additions: none at $tmp/logs/additions/end\.md$"
check 'additions takes its folder from ORCHESTRATOR_ADDITIONS' \
  "$(ORCHESTRATOR_ADDITIONS="$tmp/mine/" bash "$A" "$tmp/logs" end)" "^additions: none at $tmp/mine/end\.md$"
check 'additions takes the logs folder from ORCHESTRATOR_LOGS when its argument is empty' \
  "$(ORCHESTRATOR_LOGS="$tmp/logs" bash "$A" '' start)" '^The user is Zoe\.$'
check 'additions refuses a call without a command' "$(bash "$A" "$tmp/logs" 2>&1; echo "exit $?")" '^exit 2$'

closed_log="$tmp/closed/2026-10-21.md"
mkdir -p "$tmp/closed"
sed 's|closed by /end-orchestration|closed by /coordinator:end|' "$tmp/logs/2026-10-21.md" > "$closed_log"
state() { PATH="$STUBBED" bash "$root/scripts/machine-state.sh" "$tmp/workspace" "$tmp/logs" --log "$1" 2>&1; }
check 'machine-state reads a log closed by /coordinator:end as closed' "$(state "$closed_log")" \
  '· closed: yes at 17:22$'
check 'and one closed by /end-orchestration, its earlier name' "$(state "$tmp/logs/2026-10-21.md")" \
  '· closed: yes at 17:22$'
mkdir -p "$tmp/past"
printf '# Orchestrator log 2026-11-10\n' > "$tmp/past/2026-11-10.md"
printf '# Orchestrator log 2026-11-11\n' > "$tmp/past/2026-11-11.md"
check 'machine-state --log today takes the newest log, a day that ran past midnight' \
  "$(PATH="$STUBBED" bash "$root/scripts/machine-state.sh" "$tmp/workspace" "$tmp/past" --log today 2>&1)" \
  '^log: .*/past/2026-11-11\.md · last written'
TP="$root/scripts/topics.sh"
tdir="$tmp/topics"
mkdir -p "$tdir/refs"
tlog="$tdir/$TODAY.md"
printf '# Orchestrator log\n\n### T1 · 10:00 · Tier rows (def456ghi)\n' > "$tlog"
topics() { bash "$TP" "$tlog" "$@" 2>&1; echo "exit $?"; }
tsums() { cat "$tdir"/*.tsv "$tdir/refs"/*.md 2>/dev/null | cksum; }
ORDERS_PR="$PR/41"
LONG_SAY='the column order is approved, Zoe builds it on the export branch'
SHOWN='22 Oct'
check 'add records a topic, its file named for the day and the title' \
  "$(topics add 'Tier rows' --ticket https://app.clickup.com/t/def456ghi --via 'Open PR' --link "$ORDERS_PR" \
    --say "$LONG_SAY")" "^added: Tier rows · topics/$TODAY-topic-tier-rows\\.md$"
TIER="$tdir/refs/topics/$TODAY-topic-tier-rows.md"
TIER_NOTES="$tdir/notes/$TODAY-topic-tier-rows.md"
TIER_FOOT="Recorded $TODAY · written by topics.sh, only when a list above changes · [the coordinator's notes]"
TIER_FOOT+="(../../notes/$TODAY-topic-tier-rows.md)"
PAGE_TOP='## What you do next

Nothing right now.

## Last reply

None yet.

## Drafts to send

None.

## Files

None.'
check 'its page is the user'"'"'s seven lists, then who writes it and nothing else' \
  "$(same "$(cat "$TIER")" "# Tier rows

$PAGE_TOP

## Product changes

None recorded yet.

## Resources

1. Ticket: [def456ghi](https://app.clickup.com/t/def456ghi)
2. PR: [orders#41]($ORDERS_PR)

## Open questions

None.

$TIER_FOOT")" '^same$'
check 'its notes are the coordinator'"'"'s: its title and a TODO, no placeholder or example of the template' \
  "$(same "$(cat "$TIER_NOTES")" $'# Tier rows\n\n## TODO')" '^same$'
check 'the page keeps the shape every file the user opens keeps' "$(. "$root/scripts/ref-shape.sh"; ref_shape "$TIER" t)" \
  '^$'
check 'topics.md lists it on one line, its status linked to the PR, its date short' "$(cat "$tdir/refs/topics.md")" \
  "^1\\. \\[Tier rows\\]\\(topics/$TODAY-topic-tier-rows\\.md\\) · \\[Open PR\\]\\($ORDERS_PR\\) $SHOWN: $LONG_SAY$"
check 'and says who writes it on its last line, below the list' "$(tail -1 "$tdir/refs/topics.md")" \
  '^Written by topics\.sh: a status changes only when its topic moved\. Closed: \[archive\]\(topics-archive\.md\)\.$'
check 'nothing between its title and the list' "$(sed -n 3p "$tdir/refs/topics.md")" '^1\. '
check 'the pages sit in topics/, the lists beside the folders' "$(ls "$tdir/refs" | paste -sd, -)" \
  '^projects,releases,releases\.md,topics,topics-archive\.md,topics\.md$'
check 'releases.md and the archive are written too' "$(cat "$tdir/refs/releases.md" "$tdir/refs/topics-archive.md")" \
  '^None yet\.$'
sums="$(tsums)"
check 'add refuses a title taken, any case' "$(topics add 'TIER ROWS')" \
  '^topics\.sh: a topic titled "Tier rows" exists: one title, one topic$'
check 'add refuses a bracket in a title' "$(topics add 'Tier [rows]')" '^topics\.sh: title "Tier \[rows\]" has a bracket'
check 'add refuses a title over 24 characters: the goal'"'"'s name' "$(topics add "$(printf 'x%.0s' $(seq 25))")" \
  'has 25 characters, at most 24$'
check 'add refuses a title of three words' "$(topics add 'Tier rows today')" \
  '^topics\.sh: title "Tier rows today" has 3 words, at most 2: the short name its goal shows on the band$'
STATUS_ERR='^topics\.sh: status "PR %s: too short" shows 24 characters, 60 to 100'
check 'status refuses a line under 60 characters' \
  "$(topics status 'tier rows' --via PR --link "$ORDERS_PR" --say 'too short')" "$(printf "$STATUS_ERR" "$TODAY")"
check 'status refuses a line over 100 characters' \
  "$(topics status 'Tier rows' --via PR --link "$ORDERS_PR" --say "$LONG_SAY and more and more words")" \
  'shows 10[0-9] characters, 60 to 100'
check 'status refuses an unknown prefix' "$(topics status 'Tier rows' --via GitHub --link "$ORDERS_PR" --say x)" \
  '^topics\.sh: prefix "GitHub" is not PR, Open PR, ClickUp, Slack, Artifact, Doc or Ref$'
check 'status refuses a link of another kind than its prefix' \
  "$(topics status 'Tier rows' --via Slack --link "$ORDERS_PR" --say "$LONG_SAY")" 'Slack status links'
check 'status refuses a URL in its words' \
  "$(topics status 'Tier rows' --via Doc --link "$DOCS" --say "see $DOCS for the column order now")" 'has a URL'
check 'status refuses a Ref that is no file in the references folder' \
  "$(topics status 'Tier rows' --via Ref --link nope.md --say "$LONG_SAY")" '"nope\.md" is none$'
check 'status refuses a date after the log'"'"'s day' \
  "$(topics status 'Tier rows' --via Doc --link "$DOCS" --say "$LONG_SAY" --date "$TOMORROW")" 'is after'
check 'status refuses a date older than the status it replaces' \
  "$(topics status 'Tier rows' --via Doc --link "$DOCS" --say "$LONG_SAY" --date 2026-10-01)" 'older than'
check 'status refuses a topic it does not know, naming the open ones' \
  "$(topics status 'Tiers' --via Doc --link "$DOCS" --say "$LONG_SAY")" \
  '^topics\.sh: no topic titled "Tiers"; open: Tier rows$'
check 'and nothing refused wrote anything' "$(tsums)" "^$sums$"
mkdir -p "$tdir/refs/findings"
printf 'Columns.\n' > "$tdir/refs/findings/$TODAY-findings-columns.md"
check 'a Ref status links its file by its path in the folder' \
  "$(topics status 'Tier rows' --via Ref --link "$tdir/refs/findings/$TODAY-findings-columns.md" --say "$LONG_SAY")" \
  '^exit 0$'
check 'or by its name, found in its kind'"'"'s folder' \
  "$(topics status 'Tier rows' --via Ref --link "$TODAY-findings-columns.md" --say "$LONG_SAY")" '^exit 0$'
check 'topics.md links the ref file in its folder' "$(cat "$tdir/refs/topics.md")" \
  " · \\[Ref\\]\\(findings/$TODAY-findings-columns\\.md\\) $SHOWN:"
topics project add Columns --about 'The column work' >/dev/null
topics project link Columns 'Tier rows' >/dev/null
check 'a project file links its topics and their ref files up out of projects/' \
  "$(cat "$tdir/refs/projects/$TODAY-project-columns.md")" \
  "^1\\. \\[Tier rows\\]\\(\\.\\./topics/$TODAY-topic-tier-rows\\.md\\) · \\[Ref\\]\\(\\.\\./findings/$TODAY-findings-"
check 'and the topic file links its project up out of topics/' "$(head -1 "$TIER")" \
  "^\\[Project: Columns\\]\\(\\.\\./projects/$TODAY-project-columns\\.md\\)$"
topics project unlink Columns 'Tier rows' >/dev/null
topics status 'Tier rows' --via PR --link "$PR/45" --say "$LONG_SAY" >/dev/null
check 'a PR status records its PR on the topic, and its page lists it' "$(cat "$TIER")" \
  "^3\\. PR: \\[orders#45\\]\\($PR/45\\)$"
check 'list prints each open topic on one line, for the turn'"'"'s first read' "$(topics list)" \
  "^- Tier rows · PR $TODAY: $LONG_SAY · tickets def456ghi · PRs orders#41, orders#45 · topics/$TODAY-topic-tier-r"
PAGE_SAY='Vendors see the tier column first on the account list.'
NOT_PRODUCT="the page says what someone using the product sees; how it was built goes in your notes, $TIER_NOTES$"
check 'change add puts what changes for the people using the product on the page, numbered' \
  "$(topics change add 'Tier rows' --say "$PAGE_SAY")" "^change: Tier rows · 1\\. $PAGE_SAY$"
check 'never how it was built: a commit is refused, the notes named as its place' \
  "$(topics change add 'Tier rows' --say 'Tier column fixed in ba8a0d379f')" \
  "^topics\\.sh: --say holds a commit, ba8a0d379f: $NOT_PRODUCT"
check 'so is a worker' "$(topics change add 'Tier rows' --say 'W577 built the tier column')" \
  "^topics\\.sh: --say holds a worker's id: $NOT_PRODUCT"
check 'a path on this machine' "$(topics change add 'Tier rows' --say 'See /Users/zoe/orders for the column')" \
  "^topics\\.sh: --say holds a path on this machine: $NOT_PRODUCT"
check 'and a URL, which is a resource' "$(topics change add 'Tier rows' --say "See $DOCS for the column")" \
  '^topics\.sh: --say has a URL: a link is a resource, topics\.sh <log> resource add$'
check 'a ticket id or a count is no commit' \
  "$(topics change add 'Tier rows' --say 'Ticket 1247bx09w44: all 1234567 leads keep their tier.')" \
  '^change: Tier rows · 2\. Ticket 1247bx09w44'
check 'change add refuses a line the page holds already' "$(topics change add 'Tier rows' --say "$PAGE_SAY")" \
  '^topics\.sh: its page says so already, as number 1$'
check 'and one over 240 characters' "$(topics change add 'Tier rows' --say "$(printf 'x%.0s' $(seq 241))")" \
  '^topics\.sh: --say has 241 characters, at most 240$'
check 'change set rewrites one by the number the page shows' \
  "$(topics change set 'Tier rows' 2 --say 'Leads keep their tier.')" '^change: Tier rows · 2\. Leads keep their tier\.$'
check 'change drop takes one off' "$(topics change drop 'Tier rows' 2 >/dev/null; cat "$TIER")" 'Leads keep' absent
check 'and refuses a number the page does not show' "$(topics change drop 'Tier rows' 5)" \
  '^topics\.sh: "Tier rows" has 1 product changes on its page, no number 5$'
check 'question add lists what nobody has answered yet, with who answers it' \
  "$(topics question add 'Tier rows' --for Zoe --say 'Do subscribers see the column too?')" \
  '^question: Tier rows · 1\. Zoe: Do subscribers see the column too\?$'
check 'a question holds a "?"' "$(topics question add 'Tier rows' --for Zoe --say 'Subscribers see it')" \
  '^topics\.sh: --say holds no "\?": write it as a question$'
check 'and names who answers it in one or two words' \
  "$(topics question add 'Tier rows' --for 'Zoe and the team' --say 'Who tests it?')" 'is not one or two words'
check 'and asks it as one sentence, the case then the pick (user, 17 Dec)' \
  "$(topics question add 'Tier rows' --for Zoe --say 'Subscribers see only their orders. Show them the tier too?')" \
  '^"Subscribers see only their orders\. Show them the tier too\?": 2 sentences, not one$'

QS="$root/scripts/question-shape.sh"
shape() { bash "$QS" "$@" 2>&1; echo "exit $?"; }
check 'a question in the user'"'"'s shape passes: one sentence, the case then the pick (user, 17 Dec)' \
  "$(shape 'If an account already disconnected in the platform is marked lost in HubSpot, should it show Lost, or stay Disconnected?')" \
  '^exit 0$'
check 'a fact and then the question is two sentences' \
  "$(shape 'Some lost messages reach us without a vendor. Can the sender always send it?')" '2 sentences, not one'
check 'and says how to ask it, exit 1' \
  "$(shape 'Some lost messages reach us without a vendor. Can the sender always send it?')" \
  '^Ask it as one sentence: the case as the reader knows it, then the pick, at most 30 words'
check 'a count is refused; a day, a time, a PR number and a quoted label are not' \
  "$(shape 'After the 14 Dec release at 10:09, keep "Disqualified (2)" in the filter for #757?' \
    'Keep 18 accounts Lost?')" '^"Keep 18 accounts Lost\?": a count, 18$'
check 'a reason is refused' "$(shape 'Keep them, because the list misses them?')" 'a reason, "because"'
check 'and the work'"'"'s own words, each once' \
  "$(shape 'Does the rule skip verdicts the replay sends, or all verdict rows?')" \
  'the work.s own word "rule" · the work.s own word "verdicts" · the work.s own word "replay"$'
check 'a quoted label holding one of them passes' "$(shape 'Show email points in "Lead scoring rules" too?')" '^exit 0$'
check 'at most 30 words' "$(shape "$(printf 'word %.0s' {1..30})end?")" '31 words, at most 30'
check 'a question ends in a "?"' "$(shape 'Keep it Lost.')" 'no "\?" at its end'
check '--lines checks only a line that asks something, a "?" in a link not counted' \
  "$(shape --lines 'Hi Zoe, the page is https://x.test/p?id=2. It has 3 tabs.' '' 'Can you check the order?')" '^exit 0$'
check 'and refuses a line that asks in two sentences' \
  "$(shape --lines 'Hi Zoe,' 'The page has the tiers. Can you check the order?')" '2 sentences, not one'
check 'a draft whose question is not in that shape is refused, naming what is wrong' \
  "$(topics draft add 'Tier rows' --for Zoe --say $'Hi Zoe,\n\nThe export has 3 columns. Keep the tier first?')" \
  '^topics\.sh: the draft asks in a shape the reader has to untangle:$'
SLACK=https://acme.slack.com/archives/C1/p1
check 'resource add lists a link the user keeps finding, under its kind' \
  "$(topics resource add 'Tier rows' --via Slack --link "$SLACK" --say 'Zoe asks for the column')" \
  '^resource: Tier rows · Slack: Zoe asks for the column$'
check 'the same link a second time changes nothing' \
  "$(topics resource add 'Tier rows' --via Slack --link "$SLACK" --say 'Again')" '^resource: Tier rows lists it already$'
check 'a PR is recorded with pr, never as a resource' \
  "$(topics resource add 'Tier rows' --via PR --link "$PR/46" --say x)" \
  '^topics\.sh: a PR is recorded with: topics\.sh <log> pr <title> <url>$'
printf '# Tier column: what [vendors](x) see, in every list of the platform and its exports (22 Oct)\n' \
  > "$tdir/refs/findings/$TODAY-findings-tier.md"
topics file add 'Tier rows' --for you --link "$TODAY-findings-tier.md" >/dev/null
TIER_LISTS="${PAGE_TOP%None.}1. [Tier column](../findings/$TODAY-findings-tier.md) · Findings · for you

## Product changes

1. $PAGE_SAY

## Resources

1. Ticket: [def456ghi](https://app.clickup.com/t/def456ghi)
2. PR: [orders#41]($ORDERS_PR)
3. PR: [orders#45]($PR/45)
4. Slack: [Zoe asks for the column]($SLACK)

## Open questions

1. **Zoe**: Do subscribers see the column too?"
check 'the page is those seven lists: tickets and PRs first, a file with its kind and its title cut to fit' \
  "$(same "$(cat "$TIER")" "# Tier rows

$TIER_LISTS

$TIER_FOOT")" '^same$'
check 'page prints a lane where its page and its notes are, and the lists as numbered' \
  "$(same "$(topics page 'Tier rows' | sed '$d')" "page: $TIER · the user's: only topics.sh next, reply, draft, file, change, resource and question write it
notes: $TIER_NOTES · yours: steps, state, traps
$TIER_LISTS")" '^same$'
touch -t 202601010000 "$TIER"
touch "$tdir/before-status"
topics status 'Tier rows' --via Doc --link "$DOCS" --say "$LONG_SAY" >/dev/null
check 'a status moves the list and leaves the page alone, its time too' \
  "$([ "$TIER" -ot "$tdir/before-status" ] && grep -c "Doc\\]($DOCS)" "$tdir/refs/topics.md")" '^1$'
check 'question close takes it off the page, with its answer' \
  "$(topics question close 'Tier rows' 1 --say 'Yes, after the vendor name')" \
  '^question closed: Tier rows · Zoe: Do subscribers see the column too\? → Yes, after the vendor name$'
check 'the page then holds no open question' "$(grep -A2 '^## Open questions$' "$TIER" | tail -1)" '^None\.$'
check 'and page still prints the answer, so no lane asks it again' "$(topics page 'Tier rows')" \
  '^- Zoe: Do subscribers see the column too\? → Yes, after the vendor name$'
check 'resource drop leaves a ticket or a PR on the topic' "$(topics resource drop 'Tier rows' 3)" \
  '^topics\.sh: number 3 is a ticket or a PR, which stays on the topic: drop takes a link of resource add$'
check 'and takes a link off by the number the page shows' \
  "$(topics resource drop 'Tier rows' 4 >/dev/null; cat "$TIER")" 'slack' absent
check 'a link is one URL: a tab in it never reaches the file' \
  "$(topics resource add 'Tier rows' --via Slack --link "$SLACK"$'\textra' --say 'tab in link')" \
  '^topics\.sh: a Slack resource links one https:// URL, no space or bracket in it$'
printf '# Top\n' > "$tdir/refs/$TODAY-findings-top.md"
check 'a file at the top of the references folder, which the start would move, is no file of the page' \
  "$(topics file add 'Tier rows' --for you --link "$TODAY-findings-top.md")" \
  '^topics\.sh: a file at the top of the references folder is moved by the start: put it in its kind.s folder first$'
check 'a file made in this work is no resource' \
  "$(topics resource add 'Tier rows' --via Ref --link "$TODAY-findings-top.md" --say x)" \
  '^topics\.sh: a file made in this work is recorded with: topics\.sh <log> file add <title> --for <who> --link <path>$'
rm "$tdir/refs/$TODAY-findings-top.md"
printf '# Findings: what https://example.com/api returns\n' > "$tdir/refs/findings/$TODAY-findings-api.md"
check 'a title that holds a URL still labels its file, the URL left out' \
  "$(topics file add 'Tier rows' --for you --link "$TODAY-findings-api.md")" \
  '^file: Tier rows · Findings: what returns · for you$'
printf 'account,tier\n' > "$tdir/refs/findings/$TODAY-findings-tiers.csv"
check 'a file for someone else, a CSV found in its kind'"'"'s folder, lists who it is for' \
  "$(topics file add 'Tier rows' --for Zoe --link "$TODAY-findings-tiers.csv" --say 'Tier per account' >/dev/null
  cat "$TIER")" "^3\\. \\[Tier per account\\]\\(\\.\\./findings/$TODAY-findings-tiers\\.csv\\) · Findings · for Zoe$"
mkdir -p "$tdir/plans"
printf 'steps\n' > "$tdir/plans/tier plan.txt"
check 'a file elsewhere is linked by its absolute path, spaces encoded, labelled by its name' \
  "$(topics file add 'Tier rows' --for you --link "$tdir/plans/tier plan.txt" >/dev/null; cat "$TIER")" \
  "^4\\. \\[tier plan\\]\\($(cd "$tdir" && pwd -P)/plans/tier%20plan\\.txt\\) · for you$"
check 'an https link is a file too, its label given' \
  "$(topics file add 'Tier rows' --for you --link https://claude.ai/artifact/tier)" \
  '^topics\.sh: --say is missing: what the link opens, at most 60 characters$'
check 'a path to no file is refused' "$(topics file add 'Tier rows' --for you --link nope.csv)" \
  '^topics\.sh: --link "nope\.csv" is no file: a file of the references folder, '
check 'the same file a second time changes nothing' \
  "$(topics file add 'Tier rows' --for Zoe --link "$TODAY-findings-tiers.csv" --say 'Again')" \
  '^file: Tier rows lists it already$'
check 'file drop takes one off by the number the page shows' \
  "$(topics file drop 'Tier rows' 4 >/dev/null; cat "$TIER")" 'tier%20plan' absent
printf '%s\tresource\tRef\tfindings/%s-findings-api.md\tOld label\t\n' "$TODAY-topic-tier-rows.md" "$TODAY" \
  >> "$tdir/pages.tsv"
check 'a file listed as a resource before files had a list of their own shows under Files, for the user' \
  "$(topics render >/dev/null; sed -n '/^## Files$/,/^## Product changes$/p' "$TIER")" \
  "^4\\. \\[Old label\\]\\(\\.\\./findings/$TODAY-findings-api\\.md\\) · Findings · for you$"
topics file drop 'Tier rows' 4 >/dev/null

check 'next add needs what kind of step it is' "$(topics next add 'Tier rows' --say 'Look at it')" \
  '^topics\.sh: --do is missing: review, meeting, browser, send, release or other$'
check 'a review links the PR to review' "$(topics next add 'Tier rows' --do review --say 'Tier column')" \
  '^topics\.sh: a review step links the PR to review: --link its GitHub pull URL$'
check 'a send needs a draft on the page' "$(topics next add 'Tier rows' --do send --say 'Send Zoe the order')" \
  '^topics\.sh: a send step sends a draft of the page, which has none: write it first, topics\.sh <log> draft add'
check 'a step says what in product words, its link apart' \
  "$(topics next add 'Tier rows' --do other --say "Read $DOCS first")" '^topics\.sh: --say has a URL'
topics next add 'Tier rows' --do review --link "$PR/46" --say 'Tier column on the account list' >/dev/null
check 'a browser step may link a local page' \
  "$(topics next add 'Tier rows' --do browser --link http://localhost:3000/accounts --say 'Tier column comes first')" \
  '^next: Tier rows · 2\. browser: Tier column comes first$'
check 'the page lists what the user does next first, each step named by its kind, its link last' \
  "$(sed -n '/^## What you do next$/,/^## Last reply$/p' "$TIER")" \
  "^2\\. \\*\\*Check in the browser\\*\\*: Tier column comes first · \\[open\\]\\(http://localhost:3000/accounts\\)$"
check 'a review names its PR' "$(cat "$TIER")" \
  "^1\\. \\*\\*Review the PR, then mark it ready\\*\\*: Tier column on the account list · \\[orders#46\\]\\($PR/46\\)$"
check 'next drop takes one off' "$(topics next drop 'Tier rows' 1 >/dev/null; cat "$TIER")" 'orders#46\]' absent
check 'next clear takes every step off' "$(topics next clear 'Tier rows' >/dev/null; grep -A2 '^## What you' "$TIER")" \
  '^Nothing right now\.$'
check 'and says nothing when there was none' "$(topics next clear 'Tier rows')" '^exit 0$'

check 'a draft is the user'"'"'s text, whole' \
  "$(topics draft add 'Tier rows' --for Zoe --link "$SLACK" --say '' --say $'Hi Zoe,\n\nCan you check the order?' --say '')" \
  '^draft: Tier rows · 1\. for Zoe$'
check 'the page fences it under who gets it and where, empty lines at either end left out' \
  "$(same "$(sed -n '/^## Drafts to send$/,/^## Files$/p' "$TIER")" "## Drafts to send

1. **For Zoe** · [in Slack]($SLACK)

\`\`\`text
Hi Zoe,

Can you check the order?
\`\`\`

## Files")" '^same$'
check 'a draft holding a path on this machine is refused' \
  "$(topics draft add 'Tier rows' --for Zoe --say 'See ~/Desktop/tier.csv')" \
  '^topics\.sh: the draft holds a path on this machine, which means nothing to whoever gets it$'
check 'and one holding a fence' "$(topics draft add 'Tier rows' --for Zoe --say $'Run\n```\nx\n```')" \
  '^topics\.sh: a line of the draft is a fence: the page fences the draft itself$'
check 'and the same draft twice' \
  "$(topics draft add 'Tier rows' --for Zoe --say $'Hi Zoe,\n\nCan you check the order?')" \
  '^topics\.sh: its page holds that draft already$'
check 'with a draft, a send step is taken' "$(topics next add 'Tier rows' --do send --say 'Send Zoe the order')" \
  '^next: Tier rows · 1\. send: Send Zoe the order$'

check 'the last reply is a feature built or the user'"'"'s question answered, nothing else (user, 15 Dec)' \
  "$(topics reply 'Tier rows' --kind status --say 'Still building.')" \
  '^topics\.sh: --kind "status" is neither built nor answered$'
check 'a built reply links its draft PR' "$(topics reply 'Tier rows' --kind built --say 'Built.')" \
  '^topics\.sh: a built reply links the feature.s draft PR: its lines hold no GitHub pull URL$'
check 'an answered one names what the user asked' \
  "$(topics reply 'Tier rows' --kind answered --re 'Tier rows' --say 'Twelve.')" \
  '^topics\.sh: an answered reply names what the user asked: --re "HH:MM <their words>"$'
topics reply 'Tier rows' --kind built --say 'Vendors see the tier first.' --say "Draft PR [#46]($PR/46)" >/dev/null
check 'the page shows the last reply: what was built and its draft PR, then its lines' \
  "$(sed -n '/^## Last reply$/,/^## Drafts/p' "$TIER")" "^\\*\\*Built\\*\\*, $SHOWN · draft PR \\[orders#46\\]\\($PR/46\\)$"
topics reply 'Tier rows' --kind answered --re '14:02 why do subscribers see no tier?' \
  --say 'They have none set: 12 of 40.' --say "📄 findings/$TODAY-findings-tiers.csv" >/dev/null
check 'the next reply takes its place, the question first, a file it names linked' \
  "$(same "$(sed -n '/^## Last reply$/,/^## Drafts/p' "$TIER")" "## Last reply

**You asked**, $SHOWN 14:02: why do subscribers see no tier?

They have none set: 12 of 40.

📄 [findings/$TODAY-findings-tiers.csv](../findings/$TODAY-findings-tiers.csv)

## Drafts to send")" '^same$'
check 'draft drop takes it off once sent' "$(topics draft drop 'Tier rows' 1 >/dev/null; cat "$TIER")" 'Hi Zoe' absent

topics add 'Order export' --ticket abc123def >/dev/null
EXPORT="$tdir/refs/topics/$TODAY-topic-order-export.md"
check 'a topic without a status says so on the list' "$(cat "$tdir/refs/topics.md")" \
  "^2\\. \\[Order export\\]\\(topics/$TODAY-topic-order-export\\.md\\) · No status yet \\(recorded $SHOWN\\)\\.$"
check 'project add refuses a missing --about' "$(topics project add Exports)" 'takes <name> --about <line>'
check 'project add writes the project file' "$(topics project add Exports --about 'Every export the vendors use')" \
  "^project added: Exports · projects/$TODAY-project-exports\\.md$"
check 'project add refuses a name taken' "$(topics project add exports --about x)" 'exists'
topics project link Exports 'Order export' >/dev/null
check 'a linked topic'"'"'s page points at its project on its first line' "$(head -1 "$EXPORT")" \
  "^\\[Project: Exports\\]\\(\\.\\./projects/$TODAY-project-exports\\.md\\)$"
check 'and the project lists the topic, linked' "$(cat "$tdir/refs/projects/$TODAY-project-exports.md")" \
  "^1\\. \\[Order export\\]\\(\\.\\./topics/$TODAY-topic-order-export\\.md\\) · No status yet"
check 'a page changed by hand is copied beside the notes before it is written again, and the command says so' \
  "$(printf 'Kept.\n' >> "$EXPORT"; topics ticket 'Order export' 987zyx654)" \
  "^page: Order export was changed by hand: that text is kept in $tdir/notes/$TODAY-topic-order-export\\.by-hand-$TODAY-"
check 'the copy holds the line written by hand' \
  "$(cat "$tdir/notes/$TODAY-topic-order-export".by-hand-*.md)" '^Kept\.$'
check 'and the page no longer' "$(cat "$EXPORT")" '^Kept\.$' absent
check 'a ticket recorded as a bare id is linked in the form of the first ticket recorded with its URL' \
  "$(cat "$EXPORT")" '^2\. Ticket: \[987zyx654\]\(https://app\.clickup\.com/t/987zyx654\)$'
topics project unlink Exports 'Order export' >/dev/null
check 'unlink takes the project line off' "$(head -1 "$EXPORT")" '^# Order export$'
check 'close moves a topic to the archive' "$(topics close 'Order export'; cat "$tdir/refs/topics-archive.md")" \
  "^1\\. \\[Order export\\]\\(topics/$TODAY-topic-order-export\\.md\\) · closed $SHOWN · No status yet"
check 'its page says when it closed' "$(tail -1 "$EXPORT")" "^Recorded $TODAY · closed $TODAY · written by topics\\.sh"
check 'and takes no change until the topic is reopened' \
  "$(topics change add 'Order export' --say 'Exports carry the tier.')" \
  "^topics\\.sh: \"Order export\" was closed $TODAY: its page stays as it is; reopen it first, on the user's word$"
check 'and off the open list' "$(cat "$tdir/refs/topics.md")" 'Order export' absent
check 'a closed title still cannot be recorded again' "$(topics add 'order export')" 'exists, closed'
check 'reopen brings it back' "$(topics reopen 'Order export'; cat "$tdir/refs/topics.md")" '\[Order export\]'
printf 'no heading\n' > "$EXPORT"
check 'a page somebody emptied is written again whole by the next render' \
  "$(topics render >/dev/null; sed -n 3p "$EXPORT")" '^## What you do next$'
printf '# Order export\n\n## TODO\n\n**Next:** you — approve the [export](%s) columns\n' "$DOCS" \
  > "$tdir/notes/$TODAY-topic-order-export.md"
check 'check counts the open topics' "$(topics check)" '^topics: 2 open · stale for tickets in the log: 0 · '
check 'and lists each topic whose Next is the user'"'"'s' "$(topics check)" \
  '^- needs you: Order export · "approve the export columns"$'
printf -- '- abc123def again\n' >> "$tlog"
check 'a topic whose ticket the log names, with no status of that day, is stale' "$(topics check)" \
  '^- stale: Order export · status none$'
check 'one whose status is of that day is not' "$(topics check)" 'stale: Tier rows' absent
check 'check reads a log of an earlier day against that day' \
  "$(cp "$tlog" "$tdir/$TOMORROW.md"; bash "$TP" "$tdir/$TOMORROW.md" check)" '^- stale: Tier rows · status '"$TODAY"'$'
check 'machine-state prints the topics block' "$(PATH="$STUBBED" bash "$root/scripts/machine-state.sh" \
  "$tmp/workspace" "$tdir" --log "$tlog" 2>&1)" '^topics: 2 open'
check 'and none without a topics file' \
  "$(PATH="$STUBBED" bash "$root/scripts/machine-state.sh" "$tmp/workspace" "$tmp/closed" --log "$closed_log" 2>&1)" \
  '^topics:' absent
sdir="$tmp/split"
mkdir -p "$sdir/refs/topics" "$sdir/refs/specs"
slog="$sdir/$TODAY.md"
OLD_PAGE="$sdir/refs/topics/$TODAY-topic-old-file.md"
OLD_NOTES="$sdir/notes/$TODAY-topic-old-file.md"
OLD_KEPT="$sdir/work/before-pages/$TODAY-topic-old-file.md"
ODD_PAGE="$sdir/refs/topics/$TODAY-topic-odd-file.md"
printf 'title\tfile\trecorded\tvia\tlink\tdate\tsay\ttickets\tprs\tprojects\tclosed\n' > "$sdir/topics.tsv"
printf 'Old file\t%s-topic-old-file.md\t%s\t\t\t\t\told111\t\t\t\n' "$TODAY" "$TODAY" >> "$sdir/topics.tsv"
printf 'Odd file\t%s-topic-odd-file.md\t%s\t\t\t\t\t\t\t\t\n' "$TODAY" "$TODAY" >> "$sdir/topics.tsv"
printf '# Spec\n' > "$sdir/refs/specs/$TODAY-spec-old.md"
cat > "$OLD_PAGE" <<EOF
# Old file

## Product changes (for the demo)

A line that is no item.

1. Vendors see the
   old file.
2. Accounts too.

## TODO

**Next:** you — look at it

1. Pushed at abc1234 by W12; read [the spec](../specs/$TODAY-spec-old.md), \`[a link](in-code.md)\` and [home](~/x.md).
2. Paste:

\`\`\`text
## Product changes

1. Not a change.


Two empty lines above.
\`\`\`

3. Run it.

## Tickets and PRs

Recorded $TODAY · Tickets: old111
EOF
printf '# Odd file\n\nA line above any heading.\n\n## Next steps \n\n1. Do it.\n' > "$ODD_PAGE"
cp "$OLD_PAGE" "$sdir/old-file.before"
mkdir -p "$sdir/notes" && chmod 555 "$sdir/notes"
check 'a split whose notes cannot hold every line of the file is refused' "$(bash "$TP" "$slog" render 2>&1)" \
  "^topics\\.sh: topics/$TODAY-topic-old-file\\.md: its notes, $OLD_NOTES, would not hold every line of it: nothing is"
check 'and the file stays as it was' "$(cmp "$OLD_PAGE" "$sdir/old-file.before" && echo same)" '^same$'
chmod 755 "$sdir/notes"
split="$(bash "$TP" "$slog" render 2>&1)"
check 'a topic'"'"'s file from before pages becomes its notes at the next render, and the render says so' "$split" \
  "^split: Old file · what its file held is now its notes, $OLD_NOTES; the file as it was: $OLD_KEPT"
check 'the file as it was is kept, byte for byte' "$(cmp "$OLD_KEPT" "$sdir/old-file.before" && echo same)" '^same$'
check 'the notes hold all the coordinator wrote' "$(cat "$OLD_NOTES")" '^3\. Run it\.$'
check 'less the section topics.sh wrote' "$(cat "$OLD_NOTES")" 'Tickets and PRs|Recorded' absent
check 'a fenced block there keeps its empty lines' \
  "$(sed -n '/^```text$/,/^```$/p' "$OLD_NOTES" | grep -c '^$')" '^3$'
check 'a relative link leads where it led, by the whole path; one in code or under ~ stays as written' \
  "$(cat "$OLD_NOTES")" \
  "read \\[the spec\\]\\($sdir/refs/topics/\\.\\./specs/$TODAY-spec-old\\.md\\), \`\\[a link\\]\\(in-code\\.md\\)\` and \\[home\\]\\(~/x"
check 'its product changes become the page'"'"'s, each on one line' \
  "$(grep -A3 '^## Product changes$' "$OLD_PAGE" | sed -n 3,4p | paste -sd'|' -)" \
  '^1\. Vendors see the old file\.\|2\. Accounts too\.$'
check 'and nothing of its steps stays on the page, a fenced text that looks like the section neither' \
  "$(cat "$OLD_PAGE")" 'TODO|Pushed|no item|Not a change|Run it' absent
check 'a file with no TODO heading is split the same: no file without notes is written over' "$split" \
  "^split: Odd file · what its file held is now its notes, $sdir/notes/$TODAY-topic-odd-file\\.md; the file as it was"
check 'its notes hold the text above its first heading too' \
  "$(sed -n 3,5p "$sdir/notes/$TODAY-topic-odd-file.md" | paste -sd'|' -)" \
  '^A line above any heading\.\|\|## Next steps $'
check 'and its page is the seven lists' "$(grep -c '^## ' "$ODD_PAGE")" '^7$'
page_files() { ls -i "$sdir/refs/topics" "$sdir/refs"/*.md | cksum; }
split_files="$(page_files)"
check 'a render with nothing new replaces no file, so a page'"'"'s time is when its text last changed' \
  "$(bash "$TP" "$slog" render >/dev/null 2>&1; page_files)" "^$split_files$"
check 'nor copies a page as changed by hand' "$(ls "$sdir/notes")" 'by-hand' absent
rm "$sdir/pages-written.tsv"
check 'nor with the sums gone, while each page is the text it would write' \
  "$(bash "$TP" "$slog" render 2>&1; ls "$sdir/notes")" 'by-hand' absent
wdir="$tmp/wrapped"
mkdir -p "$wdir/templates"
printf '# <Topic>\n\n## TODO\n\n**Next:** <who> — <step>\n\n1. **Your call: <the call>.** <The fact>. Calls first;\n' \
  > "$wdir/templates/topic.md"
printf '   steps after them, so it opens on the call.\n2. <Step>.\n\n## State\n\n1. <What is true now>.\n' \
  >> "$wdir/templates/topic.md"
bash "$TP" "$wdir/$TODAY.md" add 'Wrapped' >/dev/null
check 'new notes take nothing of a template placeholder wrapped over two lines' \
  "$(same "$(cat "$wdir/notes/$TODAY-topic-wrapped.md")" $'# Wrapped\n\n## TODO')" '^same$'

printf 'title\tfile\n' > "$tdir/topics.tsv"
check 'a topics file edited by hand is refused, never read as empty' "$(topics list)" 'edited by hand'

rdir="$tmp/releases"
mkdir -p "$rdir/stubs" "$rdir/refs"
cat > "$rdir/stubs/gh" <<'EOF'
#!/bin/sh
case "$1 $2" in
  "api user") echo zoe ;;
  "api repos/acme/orders/releases?per_page=50")
    printf 'v2.1.0\t2026-10-21\tzoe\nv2.0.0\t2026-10-20\tbob\nv1.9.0\t2026-10-19\tzoe\nv1.0.0\t2026-09-01\tzoe\n' ;;
  "pr view") case "$3" in */orders/pull/41) echo aaa ;; */orders/pull/42) echo bbb ;; *) echo ;; esac ;;
  "api repos/acme/orders/compare/"*)
    case "$2" in *v1.9.0...aaa | *v2.0.0...aaa | *v2.1.0...aaa | *v2.1.0...bbb) echo behind ;; *) echo ahead ;; esac ;;
  "api repos/acme/orders/releases/tags/v2.1.0")
    printf '%s\r\n' '## Images in this release' '' '| Unit | Image tag |' '' "## What's Changed" \
      '* Tier columns in the export by @zoe in https://github.com/acme/orders/pull/42' \
      '* Bump the base image by @dependabot[bot] in https://github.com/acme/orders/pull/43' \
      '* Say who it is by @ the top by @bob in https://github.com/acme/orders/pull/44' '' '## New Contributors' \
      '* @bob made their first contribution in https://github.com/acme/orders/pull/44' '' '' \
      '**Full Changelog**: https://github.com/acme/orders/compare/v2.0.0...v2.1.0' ;;
  "api repos/acme/orders/releases/tags/v1.9.0") printf 'Hand-written notes.\n' ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$rdir/stubs/gh"
rtopics() { PATH="$rdir/stubs:/usr/bin:/bin" bash "$TP" "$rdir/$TODAY.md" "$@" 2>&1; }
rtopics add 'Export fix' --pr "$PR/41" >/dev/null
rtopics add 'Tier columns' --pr "$PR/42" --pr "$PR/43" --pr https://github.com/acme/web/pull/42 >/dev/null
recorded="$(rtopics releases acme/orders)"
check 'releases records the user'"'"'s releases of the last 30 days, the oldest first' "$recorded" \
  '^releases: recorded v1\.9\.0 · 2026-10-19 · 0 PRs · Export fix$'
check 'each with the PRs its notes list, and the topics whose PR it shipped and the release before it did not' \
  "$recorded" '^releases: recorded v2\.1\.0 · 2026-10-21 · 3 PRs · Tier columns$'
check 'never another author'"'"'s release, nor one older than 30 days' "$recorded" 'v2\.0\.0|v1\.0\.0' absent
check 'releases.md lists them, the last first, each linking its file' "$(sed -n 5,6p "$rdir/refs/releases.md")" \
  '^1\. \[v2\.1\.0\]\(releases/2026-10-21-release-orders-v2-1-0\.md\) · 21 Oct · acme/orders · \[Tier columns\]\(topics/'
RELEASE="$rdir/refs/releases/2026-10-21-release-orders-v2-1-0.md"
check 'a release'"'"'s file starts with GitHub'"'"'s What'"'"'s Changed, nothing between it and the title' \
  "$(same "$(sed -n 1,3p "$RELEASE")" $'# v2.1.0 · acme/orders · 21 Oct\n\n## What\'s Changed')" '^same$'
check 'one line per PR: its title, its author linked, its number linked to it' "$(cat "$RELEASE")" \
  '^- Tier columns in the export by \[@zoe\]\(https://github\.com/zoe\) in \[#42\]\(https://github\.com/acme/'
check 'an app author is not linked' "$(cat "$RELEASE")" '^- Bump the base image by @dependabot\[bot\] in \[#43\]'
check 'a title that holds " by @" keeps it' "$(cat "$RELEASE")" '^- Say who it is by @ the top by \[@bob\]'
check 'only the PRs under What'"'"'s Changed, in their order' "$(grep -o '#4[0-9]\]' "$RELEASE" | paste -sd, -)" \
  '^#42\],#43\],#44\]$'
check 'then the Full Changelog, linked' "$(cat "$RELEASE")" \
  '^\*\*Full Changelog\*\*: \[v2\.0\.0\.\.\.v2\.1\.0\]\(https://github\.com/acme/orders/compare/v2\.0\.0\.\.'
check 'then the topics it shipped, linked up out of releases/' "$(sed -n '/^## Topics shipped$/,/^## /p' "$RELEASE")" \
  '^1\. \[Tier columns\]\(\.\./topics/2026-10-22-topic-tier-columns\.md\)$'
check 'and keeps the shape every file the user opens keeps' "$(. "$root/scripts/ref-shape.sh"; ref_shape "$RELEASE" r)" \
  '^$'
OLDER_RELEASE="$rdir/refs/releases/2026-10-19-release-orders-v1-9-0.md"
check 'notes with no PR list say so' "$(cat "$OLDER_RELEASE")" '^Its release notes list no PR\.$'
check 'and link the compare from the release listed before it' "$(cat "$OLDER_RELEASE")" \
  '^\*\*Full Changelog\*\*: \[v1\.0\.0\.\.\.v1\.9\.0\]\(https://github\.com/acme/orders/compare/v1\.0\.0\.\.'
check 'the PRs are kept in release-prs.tsv' "$(grep -c '	v2\.1\.0	' "$rdir/release-prs.tsv")" '^3$'
check 'a second run records nothing again' "$(rtopics releases acme/orders)" \
  '^releases: nothing new by zoe in acme/orders since 2026-10-21$'
awk -F '\t' 'BEGIN { OFS = FS } $2 == "v1.9.0" { $5 = "" } { print }' "$rdir/releases.tsv" > "$rdir/releases.new"
mv "$rdir/releases.new" "$rdir/releases.tsv"
check 'releases reads the notes of a listed release not read yet, with no --tag' "$(rtopics releases acme/orders)" \
  '^releases: notes read for v1\.9\.0 · 0 PRs$'
check 'once' "$(rtopics releases acme/orders)" 'notes read' absent
rtopics pr 'Tier columns' "$PR/41" >/dev/null
check 'releases --tag counts a listed release again, for a PR recorded after it' \
  "$(rtopics releases acme/orders --tag v1.9.0)" \
  '^releases: recorded v1\.9\.0 · 2026-10-19 · 0 PRs · Export fix, Tier columns$'
check 'and keeps one row for it' "$(grep -c 'v1\.9\.0' "$rdir/refs/releases.md")" '^1$'
rtopics releases acme/orders --tag v2.1.0 >/dev/null
check 'and its PRs once' "$(grep -c '	v2\.1\.0	' "$rdir/release-prs.tsv")" '^3$'
udir="$tmp/upgrade"
mkdir -p "$udir/refs"
printf 'repo\ttag\tdate\ttopics\nacme/orders\tv1.0.0\t2026-09-01\t\n' > "$udir/releases.tsv"
utopics() { PATH="$rdir/stubs:/usr/bin:/bin" bash "$TP" "$udir/$TODAY.md" "$@" 2>&1; }
check 'a releases file of the earlier shape is read' "$(utopics render)" '^rendered 0 topics'
check 'its releases not read from GitHub say so' "$(cat "$udir/refs/releases/2026-09-01-release-orders-v1-0-0.md")" \
  '^Not read from GitHub yet\.$'
check 'notes that cannot be read are said so' "$(utopics releases acme/orders --tag v1.0.0)" \
  '^releases: recorded v1\.0\.0 · 2026-09-01 · notes not read · no topic shipped$'
check 'and the file takes the compare column on its next write' "$(head -1 "$udir/releases.tsv")" '	topics	compare$'
check 'releases --tag refuses a release not the user'"'"'s' "$(rtopics releases acme/orders --tag v2.0.0)" \
  '^topics\.sh: no release v2\.0\.0 by zoe'
check 'releases records nothing without gh' "$(PATH=/usr/bin:/bin bash "$TP" "$rdir/$TODAY.md" releases acme/orders)" \
  '^releases: gh not found, nothing recorded$'
check 'releases refuses a repo not shaped owner/repo' "$(rtopics releases orders)" 'takes one <owner>/<repo>'

lines_continuing_an_item() {
  awk 'FNR == 1 { item = 0 }
    /^[0-9]+\. / { item = 1; next }
    /^[[:space:]]+[^[:space:]]/ || (item && NF) { print FILENAME ":" FNR }
    { item = 0 }' "$@"
}
odir="$tmp/one-line"
mkdir -p "$odir/refs"
otopics() { PATH="$rdir/stubs:/usr/bin:/bin" bash "$TP" "$odir/$TODAY.md" "$@" 2>&1; }
otopics add 'Export fix' --pr "$PR/41" >/dev/null
otopics add 'Tier rows' --via ClickUp --link https://app.clickup.com/t/abc123def --say "$LONG_SAY" >/dev/null
otopics add 'Old export' --via Doc --link "$DOCS" --say "$LONG_SAY" >/dev/null
otopics add 'Order export' >/dev/null
otopics status 'Order export' --via Doc --link "$DOCS" --say "$LONG_SAY" --date 2025-12-30 >/dev/null
otopics close 'Old export' >/dev/null
otopics project add Exports --about 'Every export the vendors use' >/dev/null
otopics project link Exports 'Export fix' >/dev/null
otopics project link Exports 'Old export' >/dev/null
otopics releases acme/orders >/dev/null
otopics render >/dev/null
LISTS=("$odir/refs/topics.md" "$odir/refs/topics-archive.md" "$odir/refs/releases.md")
LISTS+=("$odir/refs/projects/$TODAY-project-exports.md")
check 'render writes every item: 3 open, 1 closed, 2 releases, 2 in the project' \
  "$(cat "${LISTS[@]}" | grep -cE '^[0-9]+\. ')" '^8$'
check 'each on one line, in every list it renders' "$(lines_continuing_an_item "${LISTS[@]}")" . absent
check 'a date of another year shows its year' "$(cat "$odir/refs/topics.md")" " 30 Dec 2025: $LONG_SAY$"
check 'a release that shipped no topic says so on its line' "$(cat "$odir/refs/releases.md")" \
  '^1\. \[v2\.1\.0\]\([^)]*\) · 21 Oct · acme/orders · No topic shipped\.$'
lists_sum="$(cat "${LISTS[@]}" | cksum)"
sed -i.bak "s/Zoe builds/Zoe$(printf '\r')builds/" "$odir/topics.tsv"
check 'render refuses a topics file holding a carriage return, which breaks an item over two lines' \
  "$(otopics render)" 'has a carriage return'
check 'and rewrites no list' "$(cat "${LISTS[@]}" | cksum)" "^$lists_sum$"


M="$root/scripts/refs-folders.sh"
mdir="$tmp/migrate"
mrefs="$mdir/refs"
mlog="$mdir/2026-11-04.md"
mkdir -p "$mrefs/2026-10-20-r2-shots" "$mdir/templates" "$mdir/work"
cp "$root"/assets/ref-templates/*.md "$mdir/templates/"
printf -- '- mallory · 2026-11-03-mallory-sync.md · 2026-11-03\n' > "$mdir/templates/new-kinds.md"
{ printf 'title\tfile\trecorded\tvia\tlink\tdate\tsay\ttickets\tprs\tprojects\tclosed\n'
  printf 'Tier rows\t2026-11-03-topic-tier-rows.md\t2026-11-03\tRef\t2026-11-03-findings-columns.md\t2026-11-03\t%s' \
    "$LONG_SAY"
  printf '\t\t\t2026-11-03-project-exports.md\t\n'
} > "$mdir/topics.tsv"
printf 'name\tfile\tcreated\tabout\nExports\t2026-11-03-project-exports.md\t2026-11-03\tEvery export\n' \
  > "$mdir/projects.tsv"
{ printf 'name\tstate\twhy\tlink\tagent\tpriority\tfrom\tref\n'
  printf 'Tier rows\twaiting on Zoe\tcolumn order\t%s\t\tp2\t\t2026-11-03-findings-columns.md\n' "$WEB/issues/9"
} > "$mdir/2026-11-04.goals.tsv"
{ printf '# Tier rows\n\n## TODO\n\n**Next:** you — read [columns](2026-11-03-findings-columns.md#top),'
  printf ' [old](2026-10-20-r2-notes.md), [shot](<2026-10-20-r2-shots/1.png>), [work](../work/x.md)'
  printf ' and [web](https://example.com/a.md)\n\n## Tickets and PRs\n\nRecorded 2026-11-03\n'
} > "$mrefs/2026-11-03-topic-tier-rows.md"
printf '# Columns\n\n## What\n\n1. See [the topic](2026-11-03-topic-tier-rows.md).\n' \
  > "$mrefs/2026-11-03-findings-columns.md"
printf '# R2 notes\n\n## Notes\n\n1. Shots in [here](2026-10-20-r2-shots/).\n' > "$mrefs/2026-10-20-r2-notes.md"
printf 'png\n' > "$mrefs/2026-10-20-r2-shots/1.png"
printf '# Release 2 map\n' > "$mrefs/2026-10-26-release-2-map.md"
printf '# Release 3: go\n\n## Do\n\n1. Tag it.\n' > "$mrefs/2026-11-05-release-r3.md"
printf '# UAT steps\n' > "$mrefs/2026-11-04-steps-uat.md"
printf 'repo\ttag\tdate\ttopics\nacme/orders\tv1.9.0\t2026-10-19\t\n' > "$mdir/releases.tsv"
printf '# Sync\n' > "$mrefs/2026-11-03-mallory-sync.md"
printf '# Exports\n' > "$mrefs/2026-11-03-project-exports.md"
printf 'notes\n' > "$mrefs/notes.txt"
mtree() { (cd "$mdir" && find . -type f | sort | xargs cksum); }
mfolders() { ORCHESTRATOR_REFS='' PATH="$rdir/stubs:$PATH" bash "$M" "$mlog" "$@" 2>&1; echo "exit $?"; }
before="$(mtree)"
dry="$(mfolders --dry-run)"
check 'refs-folders --dry-run prints each move' "$dry" \
  '^moved: 2026-11-03-topic-tier-rows\.md → topics/2026-11-03-topic-tier-rows\.md$'
check 'and the links it would rewrite' "$dry" '^links: 5 rewritten in 2 files · Ref statuses: 1 · goal refs: 1 · '
check 'kinds counted from the day the first topic was recorded, unless given' "$dry" ' · kinds since 2026-11-03 · '
check 'so a file named before then, its kind word a template'"'"'s by chance, goes to older/' "$dry" \
  '^moved: 2026-10-26-release-2-map\.md → older/2026-10-26-release-2-map\.md$'
check '--kinds-since moves it by its kind word' "$(mfolders --kinds-since 2026-10-01 --dry-run)" \
  '^moved: 2026-10-26-release-2-map\.md → release-plans/2026-10-26-release-2-map\.md$'
check 'and writes nothing' "$(mtree)" "^$(printf '%s' "$before" | head -1)"
check 'nothing at all' "$(same "$(mtree)" "$before")" '^same$'
moved="$(mfolders)"
check 'refs-folders moves a topic file to topics/, by topics.tsv' "$(ls "$mrefs/topics")" \
  '^2026-11-03-topic-tier-rows\.md$'
check 'a project file to projects/' "$(ls "$mrefs/projects")" '^2026-11-03-project-exports\.md$'
check 'a kinded file to its kind'"'"'s folder' "$(ls "$mrefs/findings")" '^2026-11-03-findings-columns\.md$'
check 'a release plan to release-plans/, apart from the release files' "$(ls "$mrefs/release-plans")" \
  '^2026-11-05-release-r3\.md$'
check 'a file from before kinds, or of a kind with no template, and a folder, to older/' \
  "$(ls "$mrefs/older" | paste -sd, -)" \
  '^2026-10-20-r2-notes\.md,2026-10-20-r2-shots,2026-10-26-release-2-map\.md,2026-11-03-mallory-sync\.md,2026-11'
check 'a draft or steps file too: they live in a topic'"'"'s TODO, never in a folder of their own' "$(ls "$mrefs")" \
  '^steps$|^drafts$' absent
check 'then the notes of the releases listed are read' "$moved" '^releases: notes read for v1\.9\.0 · 0 PRs$'
check 'so no release file says they were not' "$(cat "$mrefs/releases/2026-10-19-release-orders-v1-9-0.md")" \
  '^Its release notes list no PR\.$'
check 'it leaves an undated file and the lists in the folder itself' "$(ls "$mrefs" | LC_ALL=C sort | paste -sd, -)" \
  '^findings,notes\.txt,older,projects,release-plans,releases,releases\.md,topics,topics-archive\.md,topics\.md$'
MNOTES="$mdir/notes/2026-11-03-topic-tier-rows.md"
MFROM="$mrefs/topics"
check 'every relative link in a moved file leads where it led: a topic'"'"'s, now its notes, by the whole path' \
  "$(cat "$MNOTES")" "\\[columns\\]\\($MFROM/\\.\\./findings/2026-11-03-findings-columns\\.md#top\\), \\[old\\]\\($MFROM/\\.\\./older/"
check 'a bracketed one, and one out of the folder too' "$(cat "$MNOTES")" \
  "\\[shot\\]\\(<$MFROM/\\.\\./older/2026-10-20-r2-shots/1\\.png>\\), \\[work\\]\\($MFROM/\\.\\./\\.\\./work/x\\.md\\) and \\[web\\]\\(https://"
check 'a link back to a moved file' "$(cat "$mrefs/findings/2026-11-03-findings-columns.md")" \
  '\[the topic\]\(\.\./topics/2026-11-03-topic-tier-rows\.md\)'
check 'a link to a folder moved alongside stays as it was' "$(cat "$mrefs/older/2026-10-20-r2-notes.md")" \
  '\[here\]\(2026-10-20-r2-shots/\)'
check 'the Ref status in topics.tsv follows its file' "$(cut -f5 "$mdir/topics.tsv" | tail -1)" \
  '^findings/2026-11-03-findings-columns\.md$'
check 'so does a goal'"'"'s ref' "$(cut -f8 "$mdir/2026-11-04.goals.tsv" | tail -1)" \
  '^findings/2026-11-03-findings-columns\.md$'
check 'and the first file of a new kind' "$(cat "$mdir/templates/new-kinds.md")" \
  '^- mallory · older/2026-11-03-mallory-sync\.md · 2026-11-03$'
check 'then the lists are rendered, linking the folders' "$(cat "$mrefs/topics.md")" \
  '^1\. \[Tier rows\]\(topics/2026-11-03-topic-tier-rows\.md\) · \[Ref\]\(findings/2026-11-03-findings-columns\.md\) '
check 'and the topic'"'"'s page, its project first' "$(head -1 "$mrefs/topics/2026-11-03-topic-tier-rows.md")" \
  '^\[Project: Exports\]\(\.\./projects/2026-11-03-project-exports\.md\)$'
check 'a second run moves nothing and rewrites no link' "$(mfolders)" \
  '^links: 0 rewritten in 0 files · Ref statuses: 0 · goal refs: 0 · new-kinds\.md: 0 · kinds since 2026-11-03$'
printf 'x\n' > "$mrefs/2026-11-04-findings-late.md"
printf 'y\n' > "$mrefs/findings/2026-11-04-findings-late.md"
check 'refs-folders refuses, moving nothing, when a destination exists' "$(mfolders)" \
  '^refs-folders\.sh: nothing moved: these exist already, move them away first: findings/2026-11-04-findings-late\.md$'
check 'and leaves the file where it was' "$(cat "$mrefs/2026-11-04-findings-late.md")" '^x$'


xlogs="$tmp/turns"
mkdir -p "$xlogs"
xlog="$xlogs/$TODAY.md"
turns="$xlogs/extra-turns.md"
turn() {  # <day> <trigger> <title> [--turns <n>]
  local day="$1" trigger="$2" title="$3"
  shift 3
  bash "$G" "$xlogs/$day.md" turn add --trigger "$trigger" --title "$title" --quote "said for $title" \
    --cost "spent on $title" --avoid "fix for $title" "$@" 2>&1
  echo "exit $?"
}
check 'turn add refuses an unknown trigger' "$(turn "$TODAY" mistake 'Wrong env')" \
  '^goals\.sh: trigger "mistake" is not re-ask, correction, blocked or band$'
check 'and writes nothing' "$(ls "$xlogs")" 'extra-turns' absent
check 'turn add numbers the first entry X-001' "$(turn 2026-10-21 band 'Reply over the cap')" \
  '^added: X-001 · band · Reply over the cap$'
check 'turn add needs no log of that day, and no imported Goals lines' \
  "$(printf '**Goals**\n- Old · needs you: x\n' > "$xlog"; turn "$TODAY" re-ask 'UAT status asked twice')" \
  '^added: X-002 · re-ask · UAT status asked twice$'
turn "$TODAY" blocked 'Agent stopped on the UAT login' --turns 2 >/dev/null
turn "$TODAY" correction 'Pushed before the review' >/dev/null
turn "$TODAY" band 'Reply flagged: no Next line' >/dev/null
check 'turn add numbers on from the highest entry, across days' "$(grep '^## X-' "$turns" | tail -1)" \
  "^## X-005 \\| $TODAY — Reply flagged: no Next line$"
check 'the file starts with its intro' "$(head -1 "$turns")" '^# Extra turns$'
check 'written once' "$(grep -c '^# Extra turns' "$turns")" '^1$'
check 'an entry quotes the trigger, then its cost and the change that avoids it' \
  "$(same "$(sed -n '/^## X-003 /,/^- Avoidable/p' "$turns")" "## X-003 | $TODAY — Agent stopped on the UAT login

- Trigger: blocked — \"said for Agent stopped on the UAT login\"
- Cost: 2 turns — spent on Agent stopped on the UAT login
- Avoidable by: fix for Agent stopped on the UAT login")" '^same$'
check 'turn add refuses an entry without the change that avoids it' \
  "$(bash "$G" "$xlog" turn add --trigger band --title t --quote q --cost c 2>&1)" '^goals\.sh: turn add needs --avoid$'
check 'turn add refuses a count of turns that is not one to 99' \
  "$(turn "$TODAY" band t --turns 0)" '^goals\.sh: turns "0" is not a number from 1 to 99$'
check 'turn add refuses a log that is not a day' \
  "$(bash "$G" "$xlogs/notes.md" turn add --trigger band --title t --quote q --cost c --avoid a 2>&1)" \
  "^goals\\.sh: turn takes the day's log"
check 'turn add fails, saying so, when its folder is missing' \
  "$(bash "$G" "$tmp/nowhere/$TODAY.md" turn add --trigger band --title t --quote q --cost c --avoid a 2>&1
  echo "exit $?")" "$(printf '^goals\\.sh: could not write %s: nothing was added$' "$tmp/nowhere/extra-turns\\.md")"
chmod a-w "$turns"
check 'and when the file is read-only' "$(turn "$TODAY" band 'Read-only file')" '^exit 1$'
chmod u+w "$turns"
check 'neither adds an entry' "$(grep -c '^## X-' "$turns")" '^5$'
check 'turn summary counts the turns of the day by trigger, the file last' "$(bash "$G" "$xlog" turn summary)" \
  "^Extra turns today: 5 · re-ask 1 · correction 1 · blocked 2 · band 1 · $turns$"
check 'then the three that cost the most, in the order written among equals' \
  "$(same "$(bash "$G" "$xlog" turn summary | tail -n +2)" \
  "- X-003 blocked, 2 turns: Agent stopped on the UAT login → fix for Agent stopped on the UAT login
- X-002 re-ask: UAT status asked twice → fix for UAT status asked twice
- X-004 correction: Pushed before the review → fix for Pushed before the review")" '^same$'
check 'turn summary leaves out the other days' "$(bash "$G" "$xlog" turn summary)" 'X-001' absent
check 'turn summary says none on a day without entries' "$(bash "$G" "$xlogs/2026-10-20.md" turn summary)" \
  "^Extra turns today: none · $turns$"

C="$root/scripts/causes.sh"
check 'causes prints every entry before the summary exists' "$(bash "$C" "$xlogs")" '^new: 5$'
check 'and says the summary is not written yet' "$(bash "$C" "$xlogs")" \
  "^causes: $xlogs/extra-turn-causes\\.md · none yet$"
printf '# Extra-turn causes\n\nprocessed-through: X-003 · last-run: %s\n' "$TODAY" > "$xlogs/extra-turn-causes.md"
folded="$(bash "$C" "$xlogs")"
check 'causes prints only the entries past its watermark' "$folded" '^new: 2$'
check 'each whole' "$folded" '^- Avoidable by: fix for Reply flagged: no Next line$'
check 'and none before it' "$folded" '^## X-00[1-3] ' absent
check 'causes says when nothing is new' \
  "$(printf 'processed-through: X-005\n' > "$xlogs/extra-turn-causes.md"; bash "$C" "$xlogs")" '^new: none$'
check 'causes takes the logs folder from ORCHESTRATOR_LOGS when its argument is empty' \
  "$(ORCHESTRATOR_LOGS="$tmp/nothing" bash "$C" '')" "^turns: none at $tmp/nothing/extra-turns\\.md$"

T="$root/scripts/tell.sh"
tlogs="$tmp/tell"
mkdir -p "$tlogs"
entry='- Asked: "export the orders"
- Result: 12 passed (agent run)'
told="$(printf '%s\n' "$entry" | ORCHESTRATOR_DATE=$TODAY bash "$T" "$tlogs" brave-otter 'Order export (abc123def)')"
check 'tell names the inbox it appended to' "$told" "^inbox: $tlogs/$TODAY-inbox\.md$"
check 'tell names no coordinator while today has no log' "$told" '^coordinator: none$'
check 'tell heads the entry with the time, the session and the working name' "$(cat "$tlogs/$TODAY-inbox.md")" \
  '^## [0-9]{2}:[0-9]{2} · brave-otter · Order export \(abc123def\)$'
check 'and writes it as given' "$(cat "$tlogs/$TODAY-inbox.md")" '^- Result: 12 passed \(agent run\)$'
printf '# Orchestrator log\n\n## Current state\n\nUpdated 10:00\nSession: quick-fox (SendMessage this name)\n' \
  > "$tlogs/$TODAY.md"
told="$(printf '%s\n' "$entry" | ORCHESTRATOR_DATE=$TODAY bash "$T" "$tlogs" calm-heron 'Tier rows')"
check 'tell names the coordinator session today'"'"'s log names' "$told" '^coordinator: quick-fox$'
check 'and appends, keeping earlier entries' "$(grep -c '^## ' "$tlogs/$TODAY-inbox.md")" '^2$'
printf '# Orchestrator log\n\n## Current state\n\nUpdated 08:38\n%s\n' \
  'Session: 2026-12-16 08:38 [a47ded] (other sessions SendMessage this name) · Inbox read through 08:40' \
  > "$tlogs/$TODAY.md"
told="$(printf '%s\n' "$entry" | ORCHESTRATOR_DATE=$TODAY bash "$T" "$tlogs" calm-heron 'Tier rows')"
check 'tell names the coordinator whole, its spaces and [ref] kept (ListAgents names, SendMessage takes them)' \
  "$told" '^coordinator: 2026-12-16 08:38 \[a47ded\]$'
printf '# Orchestrator log\n\n## Current state\n\nUpdated 08:38\nSession: Day · Wed 16 Dec 08:38 · Inbox read through 08:40\n' \
  > "$tlogs/$TODAY.md"
told="$(printf '%s\n' "$entry" | ORCHESTRATOR_DATE=$TODAY bash "$T" "$tlogs" calm-heron 'Tier rows')"
check 'and a name with a · in it, written without the SendMessage note' "$told" '^coordinator: Day · Wed 16 Dec 08:38$'
mkdir -p "$tlogs/refless"
printf '# Orchestrator log\n\n## Current state\n\nUpdated 08:25\n%s\n' \
  'Session: 2026-12-06 08:25 (other sessions SendMessage this name) · Inbox read through 08:26' \
  > "$tlogs/refless/2026-12-06.md"
told="$(printf '%s\n' "$entry" | ORCHESTRATOR_DATE=2026-12-06 bash "$T" "$tlogs/refless" calm-heron 'Tier rows')"
check 'tell names a coordinator the log wrote with no [ref] as written' "$told" '^coordinator: 2026-12-06 08:25$'
check 'and the title the band renames the day session to, to find it by once renamed (session-title.ts)' "$told" \
  '^day title: Day · Sun 6 Dec$'
printf '# Orchestrator log\n\n## Current state\n\nUpdated 10:00\nSession: quick-fox (SendMessage this name)\n' \
  > "$tlogs/$TODAY.md"
sed -i.bak 's/^Updated 10:00$/Updated 17:00 · closed by \/coordinator:end/' "$tlogs/$TODAY.md"
told="$(printf '%s\n' "$entry" | ORCHESTRATOR_DATE=$TODAY bash "$T" "$tlogs" calm-heron 'Tier rows')"
check 'tell names no coordinator once the day is closed' "$told" '^coordinator: none$'
check 'and no day title' "$told" '^day title: ' absent
check 'tell takes the logs folder from ORCHESTRATOR_LOGS when its argument is empty' \
  "$(printf '%s\n' "$entry" | ORCHESTRATOR_LOGS="$tlogs" ORCHESTRATOR_DATE=$TODAY bash "$T" '' calm-heron 'x')" \
  "^inbox: $tlogs/$TODAY-inbox\.md$"
check 'tell refuses an empty entry' "$(printf '' | bash "$T" "$tlogs" calm-heron 'x' 2>&1; echo "exit $?")" \
  '^exit 1$'

LN="$root/scripts/lanes.sh"
llog="$tmp/lanes/2026-10-23.md"
mkdir -p "$tmp/lanes"
sed -e 's/{{DATE}}/2026-10-23/' -e 's/{{TIME}}/09:00/' -e 's|{{RULES}}|rules|' "$root/assets/log-template.md" > "$llog"
printf '\n### T4 · 09:10 · Order export (abc)\n- Asked: "export it"\n\n### T5 · 09:20 · Tier rows\n- Asked: x\n' \
  >> "$llog"
with_topics "$llog" 'Order export' 'Tier rows' 'Docs site'
bash "$TP" "$llog" ticket 'Order export' 'https://app.clickup.com/t/86abc123' > /dev/null
bash "$TP" "$llog" pr 'Tier rows' "$PR/77" > /dev/null
for name in 'Order export' 'Tier rows' 'Docs site'; do
  bash "$G" "$llog" add "$name" --state 'needs you' --why 'act on it' --link "$PR/1" > /dev/null
done
lanes() { bash "$LN" "$llog" "$@" 2>&1; }
check 'route takes the goal picked on the band' "$(lanes route user --picked 'tier rows' --text 'push it')" '^Tier rows$'
check 'route takes the topic the words name before the picked goal' \
  "$(lanes route user --picked 'tier rows' --text 'docs site: shipped?')" '^Docs site$'
check 'route takes the one topic a ticket id names, CU- prefix or not' \
  "$(lanes route user --text 'how is CU-86abc123?')" '^Order export$'
check 'route takes the one topic a PR number names' "$(lanes route user --text 'merge #77')" '^Tier rows$'
check 'route takes the one topic its title names, any case' "$(lanes route tell --text 'docs site: shipped')" \
  '^Docs site$'
check 'route takes a tell to the goal its first line names, though its other lines name another' \
  "$(lanes route tell --text $'TELL from 2026-12-16 08:38 [a47ded]\nExport (86abc123): merged\n- Changed: see #77')" \
  '^Order export$'
check 'and by its other lines when its first names none, never by who sent it' \
  "$(lanes route tell --text $'TELL from docs-site\nGateway alerts: merged\n- Changed: see #77')" '^Tier rows$'
check 'a tell never goes to day, though it quotes a command' \
  "$(lanes route tell --text $'TELL from s\nGateway alerts: merged\n- Asked: run /coordinator:end')" '^general$'
check 'route sends words naming two topics to general' \
  "$(lanes route user --text 'order export and tier rows')" '^general$'
check 'route sends words naming none to general' "$(lanes route user --text 'status?')" '^general$'
check 'route sends a command line to day' "$(lanes route user --text '/coordinator:end note')" '^day$'
check 'and a command typed after other words' \
  "$(lanes route user --picked 'tier rows' --text 'you can not do it, can you? /coordinator:end')" '^day$'
check 'route ignores a picked goal that is not open' \
  "$(lanes route user --picked 'Old goal' --text 'status?')" '^general$'

plog="$tmp/pick/2026-10-23.md"
mkdir -p "$tmp/pick"
sed -e 's/{{DATE}}/2026-10-23/' -e 's/{{TIME}}/09:00/' -e 's|{{RULES}}|rules|' "$root/assets/log-template.md" > "$plog"
with_topics "$plog" 'Order export' 'Tier rows' 'Docs site'
for name in 'Order export' 'Tier rows' 'Docs site'; do
  bash "$G" "$plog" add "$name" --state 'needs you' --why 'act on it' --link "$PR/1" > /dev/null
done
pgoals() { bash "$G" "$plog" "$@" > /dev/null 2>&1; }
pgoals thread add 'Tier rows' --re '09:05 rows?' --say 'Tier rows are in.'
pgoals reply --new
pgoals thread add 'Order export' --re '09:10 export?' --say 'Export runs nightly.'
pgoals thread append 'Order export' --re '09:20 and the seeder?' --say 'The seeder ran on UAT.'
pgoals reply --new
latest="$(bash "$LN" "$plog" latest 2>&1)"
check 'latest puts the goal whose reply was printed last first' "$(printf '%s\n' "$latest" | head -1)" \
  '^## Order export · printed [0-9]{2}:[0-9]{2} · needs you: act on it$'
check 'and gives its last part, from the words it answers' "$latest" '^\*\*You, 09:20:\*\* and the seeder\?$'
check 'and that part only' "$latest" 'Export runs nightly' absent
check 'latest names a goal shown nothing today last' "$(printf '%s\n' "$latest" | grep '^## ' | tail -1)" \
  '^## Docs site · not today · needs you: act on it$'

PL="$root/scripts/pick-lane.sh"
calls="$tmp/pick/call"
cat > "$tmp/stubs/claude-pick" <<'EOF'
#!/bin/sh
ls -A > "$PICK_CALLS.ls"
printf '%s\n' "$@" > "$PICK_CALLS.args"
cat > "$PICK_CALLS.prompt"
[ -z "${PICK_SLEEP-}" ] || sleep "$PICK_SLEEP"
printf '%s' "$PICK"
EOF
chmod +x "$tmp/stubs/claude-pick"
pick() {  # <the model's structured output> [<words>]
  PICK="{\"structured_output\":$1}" PICK_CALLS="$calls" ORCHESTRATOR_CLAUDE="$tmp/stubs/claude-pick" \
    bash "$PL" "$plog" --text "${2:-and?}" 2>&1
  echo "exit $?"
}
T=$'\t'
picked() { pick "$@" | sed '/^exit /d' | paste -sd '|' -; }  # its lines joined by |
check 'pick-lane prints the goal the model is sure of' \
  "$(picked '{"goals":["Order export"],"sure":true,"options":[]}')" "^sure${T}Order export$"
check 'pick-lane prints every goal the model is sure of, each once' \
  "$(picked '{"goals":["Order export","Tier rows","Order export"],"sure":true,"options":[]}')" \
  "^sure${T}Order export${T}Tier rows$"
check 'general beside a goal is dropped: general is picked only alone' \
  "$(picked '{"goals":["general","Tier rows"],"sure":true,"options":[]}')" "^sure${T}Tier rows$"
check 'pick-lane prints the options when the model is unsure: its picks first, each once, three goals at most, general last' \
  "$(picked '{"goals":["Tier rows"],"sure":false,"options":["Order export","Tier rows","Old goal","general","Docs site"]}')" \
  "^unsure${T}Tier rows[|]Tier rows${T}Order export${T}Docs site${T}general$"
check 'unsure between two picks, both lead the options' \
  "$(picked '{"goals":["Docs site","Tier rows"],"sure":false,"options":["Order export"]}')" \
  "^unsure${T}Docs site${T}Tier rows[|]Docs site${T}Tier rows${T}Order export${T}general$"
check 'unsure, the options end with general even when the model did not list it' \
  "$(picked '{"goals":["Order export"],"sure":false,"options":["Tier rows"]}')" \
  "^unsure${T}Order export[|]Order export${T}Tier rows${T}general$"
check 'unsure with no other goal, its pick and general are both offered' \
  "$(picked '{"goals":["Order export"],"sure":false,"options":[]}')" "^unsure${T}Order export[|]Order export${T}general$"
check 'unsure with general as its pick, general stays the pick and comes last' \
  "$(picked '{"goals":["general"],"sure":false,"options":["general","Tier rows"]}')" "^unsure${T}general[|]Tier rows${T}general$"
check 'pick-lane fails on a name no open goal has' "$(pick '{"goals":["Re-approve PR"],"sure":true,"options":[]}')" \
  '^pick-lane\.sh: the model named "Re-approve PR", no open goal$'
check 'and on any picked name no open goal has' \
  "$(pick '{"goals":["Tier rows","Re-approve PR"],"sure":true,"options":[]}')" \
  '^pick-lane\.sh: the model named "Tier rows, Re-approve PR", no open goal$'
check 'and on no goal at all' "$(pick '{"goals":[],"sure":true,"options":[]}')" '^pick-lane\.sh: the model named ""'
check 'pick-lane fails on an answer with no structured output' \
  "$(PICK=oops PICK_CALLS="$calls" ORCHESTRATOR_CLAUDE="$tmp/stubs/claude-pick" bash "$PL" "$plog" --text x 2>&1)" \
  "the model's answer has no structured output: oops"
check 'pick-lane gives up on a model that does not answer in time' \
  "$(PICK_SLEEP=3 ORCHESTRATOR_ROUTER_SECONDS=1 pick '{"goals":["general"],"sure":true,"options":[]}')" \
  '^pick-lane\.sh: the model did not answer'
pick '{"goals":["general"],"sure":true,"options":[]}' 'ok run it' > /dev/null
check 'pick-lane calls haiku with no tools, no MCP server and no saved session' "$(tr '\n' ' ' < "$calls.args")" \
  '--model haiku --setting-sources project --strict-mcp-config --tools  --no-session-persistence'
check 'and limits its answer to the open goals and general' "$(cat "$calls.args")" \
  '"enum":\["Order export","Tier rows","Docs site","general"\]'
check 'in a folder of its own, so no settings, plugin or memory of the user'"'"'s load' "$(tr '\n' ' ' < "$calls.ls")" \
  '^err prompt $'
check 'and shows the model each goal'"'"'s latest reply, then the message' "$(cat "$calls.prompt")" \
  '^The seeder ran on UAT\.$'
check 'the message last' "$(tail -2 "$calls.prompt" | tr '\n' ' ')" '^The message: ok run it $'
check 'pick-lane refuses no words' "$(bash "$PL" "$plog" --text '' 2>&1)" '^pick-lane\.sh: --text is empty$'
elog="$tmp/pick-none/2026-10-23.md"
mkdir -p "$tmp/pick-none" && cp "$tmp/pick/2026-10-23.md" "$elog"
rm -f "$calls.args"
check 'with no goal open pick-lane prints general and asks no model' \
  "$(PICK_CALLS="$calls" ORCHESTRATOR_CLAUDE="$tmp/stubs/claude-pick" bash "$PL" "$elog" --text x 2>&1)" "^sure${T}general$"
check 'no model was asked' "$([ -f "$calls.args" ] && echo asked)" '^asked$' absent

first="$(printf 'USER 10:00\npush it\n' | lanes inbox add 'Tier rows' --time 100)"
check 'inbox add files the message in the lane'"'"'s inbox, named by time and kind' "$first" \
  "^$tmp/lanes/.lanes/goal-tier-rows/inbox/100-[0-9]+-user\\.md$"
check 'inbox add refuses an empty message' "$(printf '' | lanes inbox add 'Tier rows'; echo "exit $?")" '^exit 1$'
sent="$(ORCHESTRATOR_LANE='Order export' lanes send 'tier rows' --text 'rebase on the export fix')"
check 'send files a LANE message in the other lane, its open spelling' "$sent" '^sent to Tier rows$'
check 'and heads it with the lane it came from' "$(cat "$(lanes inbox list 'Tier rows' | tail -1)")" \
  '^LANE from Order export [0-9]{2}:[0-9]{2}$'
check 'send refuses a lane no open goal is named for, naming the open ones' \
  "$(ORCHESTRATOR_LANE='Order export' lanes send 'Old goal' --text x)" 'open: Order export, Tier rows, Docs site'
check 'send refuses the sender'"'"'s own lane' "$(ORCHESTRATOR_LANE='Order export' lanes send 'order export' --text x)" \
  'is your own lane'
check 'inbox waiting names each lane with a message not delivered' "$(lanes inbox waiting)" '^Tier rows$'
lanes inbox sent agent-1 "$first" > /dev/null
check 'inbox list --unsent leaves out what was delivered' "$(lanes inbox list 'Tier rows' --unsent | wc -l)" '^ *1$'
check 'inbox list keeps a delivered message until it is done' "$(lanes inbox list 'Tier rows' | wc -l)" '^ *2$'
lanes inbox back agent-1 > /dev/null
check 'inbox back puts a stopped agent'"'"'s messages back, undelivered' \
  "$(lanes inbox list 'Tier rows' --unsent | wc -l)" '^ *2$'
retried="$(lanes inbox list 'Tier rows' --unsent | head -1)"
check 'and counts each time it does' "$retried" '-user\.r1\.md$'
lanes inbox sent agent-3 "$retried" > /dev/null && lanes inbox back agent-3 "$retried" > /dev/null
retried="$(lanes inbox list 'Tier rows' --unsent | grep -- '-user\.r2\.md$')"
lanes inbox sent agent-4 "$retried" > /dev/null
check 'a third give-back drops the message to done as failed, saying so' "$(lanes inbox back agent-4)" \
  "^dropped: $tmp/lanes/\\.lanes/goal-tier-rows/done/100-[0-9]+-user\\.failed$"
printf 'USER 10:01\npush it\n' | lanes inbox add 'Tier rows' --time 101 > /dev/null
first_two="$(lanes inbox list 'Tier rows' | head -2)"
lanes inbox sent agent-2 $(lanes inbox list 'Tier rows') > /dev/null
lanes inbox done agent-2 $(printf '%s\n' "$first_two" | head -1) > /dev/null
check 'inbox done with files names only those' "$(lanes inbox list 'Tier rows' | wc -l)" '^ *1$'
lanes inbox done agent-2 > /dev/null
check 'inbox done moves every message the agent was given out of the inbox' "$(lanes inbox list 'Tier rows')" '^$'
check 'into the lane'"'"'s done folder' "$(ls "$tmp/lanes/.lanes/goal-tier-rows/done" | grep -c '\.md$')" '^2$'
check 'a coordinator may not move messages, only send them' \
  "$(ORCHESTRATOR_LANE='Tier rows' lanes inbox done agent-2)" 'lanes.sh inbox is the band.s'

printf 'USER 10:05\nwhich base?\n' | lanes inbox add 'Order export' > /dev/null
picked="$(ORCHESTRATOR_LANE='Order export' lanes pickup 'Order export')"
check 'pickup prints the lane'"'"'s goal' "$picked" '^goal: - Order export · needs you: act on it'
check 'its topic'"'"'s page, whole path, as the user'"'"'s' "$picked" \
  "^page: $tmp/lanes/refs/topics/2026-10-23-topic-order-export\\.md · the user's: only topics\\.sh next, reply, draft, file,"
check 'its own notes, whole path' "$picked" \
  "^notes: $tmp/lanes/notes/2026-10-23-topic-order-export\\.md · yours: steps, state, traps$"
check 'the page'"'"'s lists, and what to do while it records no product change' "$picked" \
  "^page: no product change recorded yet: .* topics\\.sh <log> change add \"Order export\" --say '<text>'$"
check 'but none of its messages, which reach the coordinator in its prompt' "$picked" 'which base' absent
check 'but no other lane'"'"'s goal' "$picked" 'Tier rows' absent
check 'pickup for general lists every open goal' "$(lanes pickup general)" '^- Docs site · needs you'
check 'a lane that handled nothing has no earlier messages' \
  "$(lanes pickup 'Docs site' | sed -n '/^earlier messages/{n;p;}')" '^- none$'

rlog="$tmp/prs/2026-10-23.md"
mkdir -p "$tmp/prs"
sed -e 's/{{DATE}}/2026-10-23/' -e 's/{{TIME}}/09:00/' -e 's|{{RULES}}|rules|' "$root/assets/log-template.md" > "$rlog"
with_topics "$rlog" 'Order export' 'Tier rows' 'Docs site'
rtopic="$(ls "$tmp/prs/notes/"*order-export.md)"
todo "$rtopic" "you — merge [#62]($PR/62)" "1. [#63]($PR/63) and $PR/64 went in; [#61]($PR/61) again
2. Then $PR/65, the same as https://www.github.com/Acme/Orders/pull/0061"
printf '\n## Notes\n\nOld: %s\n' "$PR/66" >> "$rtopic"
bash "$G" "$rlog" add 'Order export' --state 'needs you' --why 'merge it' --link "$PR/61" > /dev/null
bash "$G" "$rlog" add 'Tier rows' --state 'needs you' --why "review [#62]($PR/62)" --link "$PR/65" > /dev/null
bash "$G" "$rlog" add 'Docs site' --state 'needs you' --why 'act on it' --link https://app.clickup.com/t/86ab > /dev/null
rpick() { bash "$LN" "$rlog" pickup "$@" 2>&1; echo "exit $?"; }
picked="$(rpick 'Order export')"
check 'pickup prints the state of the PR the goal links, after the topic'"'"'s page' \
  "$(printf '%s\n' "$picked" | grep -A1 '^page: no product change' | tail -1)" '^PR acme/orders#61: open$'
check 'and marks a draft' "$picked" '^PR acme/orders#62: open \(draft\)$'
check 'flags a merged PR the TODO of its notes still links, with its day' "$picked" \
  '^PR acme/orders#63: MERGED 2026-10-21 — the goal or TODO still points at it$'
check 'and a closed one, linked bare' "$picked" \
  '^PR acme/orders#64: CLOSED 2026-10-20 — the goal or TODO still points at it$'
check 'each PR once, whatever the case of its repo, www or zeros before its number' \
  "$(printf '%s\n' "$picked" | grep -ci '^PR acme/orders#0*61:')" '^1$'
check 'nor a PR outside the TODO' "$picked" '#66' absent
check 'a PR gh cannot read is one line saying why, beside the ones it read' "$picked" \
  '^PR states unknown: HTTP 401: Bad credentials \(https://api\.github\.com/graphql\) \(acme/orders#65\)$'
check 'and pickup goes on' "$picked" '^exit 0$'
check 'a PR the goal'"'"'s why links counts too' "$(rpick 'Tier rows')" '^PR acme/orders#62: open \(draft\)$'
failing="$(ORCHESTRATOR_GH="$tmp/stubs/docker" rpick 'Order export')"
check 'gh failing for every PR is one line' "$failing" \
  '^PR states unknown: gh failed \(acme/orders#61, acme/orders#62, acme/orders#63, acme/orders#64, acme/orders#65\)$'
check 'and the pickup still ends well' "$failing" '^exit 0$'
printf '#!/bin/sh\ntrap "" ALRM\nsleep 30\n' > "$tmp/stubs/gh-hangs" && chmod +x "$tmp/stubs/gh-hangs"
started=$SECONDS
hung="$(ORCHESTRATOR_GH="$tmp/stubs/gh-hangs" rpick 'Order export')"
check 'a gh that ignores SIGALRM and hangs is killed at the 5 s cut-off' "$((SECONDS - started))" '^([5-9])$'
check 'and is one line saying so' "$hung" '^PR states unknown: gh gave no answer in 5s \(acme/orders#61, '
check 'and the pickup still ends well, after it' "$hung" '^exit 0$'
check 'gh missing is one line' "$(ORCHESTRATOR_GH="$tmp/stubs/no-gh" rpick 'Order export')" \
  '^PR states unknown: gh not found$'
check 'a lane linking no PR prints none' "$(rpick 'Docs site')" '^PR ' absent
check 'nor does general' "$(rpick general)" '^PR ' absent

printf 'USER 12:00\nship it as one release\nLane: is a word I use\nPicked goal: Order export\nLane: Order export\n' \
  | lanes inbox add 'Order export' --time 1792756800000 > /dev/null
printf 'WORKER a1\n412 passed\n' | lanes inbox add 'Order export' > /dev/null
lanes inbox sent agent-5 $(lanes inbox list 'Order export') > /dev/null && lanes inbox done agent-5 > /dev/null
picked="$(ORCHESTRATOR_LANE='Order export' lanes pickup 'Order export')"
check 'pickup prints a handled message whole, under the day it came' \
  "$(printf '%s\n' "$picked" | sed -n '/^\[2026-10-23\]$/,/^$/p' | paste -sd '|' -)" \
  '^\[2026-10-23\]\|USER 12:00\|ship it as one release\|Lane: is a word I use\|$'
check 'and every other one the lane handled' "$picked" '^which base\?$'
check 'without the band'"'"'s closing lines' "$picked" '^(Picked goal|Lane): Order export' absent
check 'but no worker'"'"'s result' "$picked" '412 passed' absent

mkdir -p "$tmp/lanes/briefs" && touch "$tmp/lanes/briefs/9.md" "$tmp/lanes/briefs/12-plan.md"
for n in 1 2 3 4; do lanes brief new > "$tmp/lanes/brief-$n" & done
wait
check 'brief new, run side by side, gives each run its own next number' \
  "$(cat "$tmp/lanes/brief-"* | xargs -n1 basename | sort -n | paste -sd, -)" '^10\.md,11\.md,12\.md,13\.md$'
check 'task add numbers the entry after the log'"'"'s highest' \
  "$(ORCHESTRATOR_LANE='Order export' lanes task add --title 'Order export (abc)' --line 'Asked: "base?"')" '^T6$'
check 'and stamps it with its time and lane' "$(cat "$llog")" \
  '^### T6 · [0-9]{2}:[0-9]{2} · Order export \(abc\) · lane Order export$'
lanes task line T4 --line 'Result: 12 passed' > /dev/null
check 'task line adds to the end of that entry, before the next' \
  "$(sed -n '/^### T4/,/^### T5/p' "$llog" | grep -v '^$' | tail -2 | head -1)" '^- Result: 12 passed$'
check 'task line refuses an entry the log lacks' "$(lanes task line T40 --line x)" 'no entry T40'
lanes decision add --text 'Zoe: launch moved' > /dev/null
check 'decision add replaces the none line under Decisions' "$(sed -n '/^\*\*Decisions/,/^$/p' "$llog")" \
  '^- Zoe: launch moved \(shell [0-9]{2}:[0-9]{2}\)$'
decisions="$tmp/lanes/product-decisions.md"
decide() { lanes decision product "$@"; echo "exit $?"; }
check 'decision product refuses an entry without the user'"'"'s words' "$(decide --title 'Totals per day')" \
  '^lanes\.sh: decision product needs --quote: '
check 'and writes nothing' "$(ls "$tmp/lanes")" 'product-decisions' absent
check 'decision product refuses a line break' "$(decide --title 'Totals per day' --quote $'per day\nok')" \
  '^lanes\.sh: --quote has a line break: one line$'
check 'decision product numbers the first entry D-001' \
  "$(ORCHESTRATOR_LANE='Order export' decide --title 'Totals per day' --quote 'per day, not per week' \
    --why 'vendors bill daily' --instead 'per week')" '^added: D-001 · Totals per day$'
check 'the file starts with its intro' "$(head -1 "$decisions")" '^# Product decisions$'
check 'an entry names the lane'"'"'s topic and its tickets, then why, what was not picked and the user'"'"'s words' \
  "$(same "$(sed -n '/^## D-001 /,$p' "$decisions")" "## D-001 | 2026-10-23 — Totals per day

- Topic: Order export · https://app.clickup.com/t/86abc123
- Why: vendors bill daily
- Instead of: per week
- Said: \"per day, not per week\"")" '^same$'
check 'and adds its line under the day'"'"'s Decisions' "$(sed -n '/^\*\*Decisions/,/^$/p' "$llog")" \
  '^- Order export: Totals per day \(the user, D-001\) \(Order export [0-9]{2}:[0-9]{2}\)$'
check 'general names the topic with --topic' \
  "$(ORCHESTRATOR_LANE=general decide --title 'Tiers by name' --quote 'by name' --topic 'Tier rows' > /dev/null
    sed -n '/^## D-002 /,$p' "$decisions")" '^- Topic: Tier rows$'
check 'with no topic, the entry has no Topic line' \
  "$(decide --title 'Docs stay public' --quote 'keep them public' > /dev/null; sed -n '/^## D-003 /,$p' "$decisions")" \
  '^- Topic:' absent
check 'and its Decisions line no topic' "$(sed -n '/^\*\*Decisions/,/^$/p' "$llog")" \
  '^- Docs stay public \(the user, D-003\) \(shell [0-9]{2}:[0-9]{2}\)$'
check 'ORCHESTRATOR_PRODUCT_DECISIONS names another file' \
  "$(ORCHESTRATOR_PRODUCT_DECISIONS="$tmp/decided.md" decide --title 'x' --quote 'y' > /dev/null
    grep '^## D-' "$tmp/decided.md")" '^## D-001 \| 2026-10-23 — x$'
check 'ask add takes the day'"'"'s next Q number' "$(lanes ask add 'Tier rows' --questions '{"questions":[]}')" '^Q1$'
check 'ask lane names who asked it' "$(lanes ask lane Q1)" '^Tier rows$'
check 'pickup lists the lane'"'"'s open questions' "$(ORCHESTRATOR_LANE='Tier rows' lanes pickup 'Tier rows')" \
  '^- Q1 · '
lanes ask answered Q1 > /dev/null
check 'and leaves out an answered one' "$(lanes pickup 'Tier rows' | sed -n '/^questions open:/{n;p;}')" '^- none$'

bash "$G" "$llog" thread add 'Order export' --re '10:00 base?' --say 'main' > /dev/null
bash "$G" "$llog" thread add 'Tier rows' --re '10:01 order?' --say 'by name' > /dev/null
first="$(bash "$G" "$llog" reply --new 2>&1)"
check 'reply --new prints the threads no reply printed yet' "$first" '^### Tier rows$'
bash "$G" "$llog" thread append 'Order export' --re '10:05 and dates?' --say 'two of them' > /dev/null
again="$(bash "$G" "$llog" reply --new 2>&1)"
check 'and after one changes, that thread only' "$again" '^### Tier rows$' absent
check 'as it now stands' "$again" '^two of them$'
check 'with nothing new it refuses, saying so' "$(bash "$G" "$llog" reply --new 2>&1; echo "exit $?")" \
  'nothing new: every thread was printed as it stands'
check 'reply --status prints a thread not seen yet, though a reply printed it' \
  "$(bash "$G" "$llog" reply --status 2>&1)" '^### Tier rows$'
bash "$G" "$llog" thread append 'Order export' --re '10:09 and the totals?' --say 'summed per day' > /dev/null
delta="$(bash "$G" "$llog" reply --new 2>&1)"
check 'reply --new prints a grown thread from its first part not printed yet' "$delta" '^summed per day$'
check 'and leaves out the parts printed before' "$delta" '^two of them$' absent
check 'under the thread'"'"'s heading still' "$delta" '^### Order export$'
check 'reply --status prints a thread not seen yet whole, parts printed before too' \
  "$(bash "$G" "$llog" reply --status 2>&1)" '^two of them$'

scope() { ORCHESTRATOR_LANE="$1" bash "$2" "$llog" "${@:3}" 2>&1; echo "exit $?"; }
check 'a goal'"'"'s lane may not set another goal, and is told where to send it' \
  "$(scope 'Order export' "$G" set 'Tier rows' --keep)" \
  '"Tier rows" is the Tier rows lane.s, not yours \(Order export\): send it there with bash .*lanes\.sh'
check 'it may set its own' "$(scope 'Order export' "$G" set 'order export' --keep)" '^exit 0$'
check 'only general adds a goal' "$(scope 'Order export' "$G" add 'New one' --state 'needs you' --why x)" \
  'A new goal runs in the general lane'
check 'a lane may not rename its goal' "$(scope 'Order export' "$G" set 'Order export' --name 'Export')" \
  'A rename runs in the general lane'
check 'nor print the reply, the band'"'"'s' "$(scope 'Order export' "$G" reply)" 'The band prints the reply'
check 'a lane writes the none thread only from general' \
  "$(scope 'Order export' "$G" thread add none --re '10:00 hi' --say 'hello')" 'The none thread runs in the general'
check 'topics.sh: a lane may not move another topic' \
  "$(scope 'Order export' "$TP" status 'Tier rows' --via Doc --link "$DOCS" --say 'Moved along by the test here')" \
  'is the Tier rows lane.s'
check 'day writes any goal' "$(scope day "$G" set 'Tier rows' --keep)" '^exit 0$'
check 'a lane named in another case is the same lane' "$(scope Day "$G" set 'Tier rows' --keep)" '^exit 0$'
check 'no lane picks a goal, day included: the pick is the user'"'"'s, in the band' \
  "$(scope day "$G" pick 'Tier rows')" "^goals\\.sh: pick is the band's$"
check 'no goal takes a lane'"'"'s name' "$(scope general "$G" add 'General' --state 'needs you' --why x)" \
  'is a lane.s name'

unlocked=0 locked=0
for round in 1 2 3 4 5; do
  for lock in off ''; do
    for name in 'Order export' 'Tier rows' 'Docs site'; do
      ORCHESTRATOR_WRITE_LOCK=$lock bash "$G" "$llog" set "$name" --state 'waiting on Zoe' > /dev/null 2>&1 &
    done
    wait
    [ "$(awk -F'\t' 'NR > 1 && $2 == "waiting on Zoe"' "$tmp/lanes/2026-10-23.goals.tsv" | wc -l | tr -d ' ')" = 3 ] \
      || { [ -n "$lock" ] && unlocked=$((unlocked + 1)) || locked=$((locked + 1)); }
    for name in 'Order export' 'Tier rows' 'Docs site'; do
      bash "$G" "$llog" set "$name" --state 'needs you' > /dev/null
    done
  done
done
check 'three lanes writing goals at once keep every change under the lock' "$locked" '^0$'
check 'which the lock is what keeps: without it some change is lost' "$unlocked" '^[1-5]$'
mkdir -p "$tmp/lanes/.lanes/.write.lock" && echo 999999 > "$tmp/lanes/.lanes/.write.lock/pid"
check 'a lock its holder left behind when it died is taken over' \
  "$(bash "$G" "$llog" set 'Docs site' --keep 2>&1; echo "exit $?")" '^exit 0$'
sleep 60 & holder=$!
disown "$holder" 2> /dev/null
mkdir -p "$tmp/lanes/.lanes/.write.lock" && echo "$holder" > "$tmp/lanes/.lanes/.write.lock/pid"
touch -t 202001010000 "$tmp/lanes/.lanes/.write.lock"
check 'a live holder keeps its lock however old it is, the waiter refused' \
  "$( (. "$root/scripts/lock.sh"; LOCK_WAIT_SECONDS=1; take_write_lock "$tmp/lanes") 2>&1; echo "exit $?")" \
  "held by process $holder"
kill "$holder" 2> /dev/null
check 'the lock'"'"'s owner releases it on exit, and only its owner' \
  "$(bash "$G" "$llog" set 'Docs site' --keep > /dev/null 2>&1; ls -a "$tmp/lanes/.lanes")" '\.write\.lock' absent

# a shared-mode session works its goal itself: its agent is session:<id>
slog="$tmp/shared/$TODAY.md"
mkdir -p "$tmp/shared" && cp "$root/assets/log-template.md" "$slog"
with_topics "$slog" 'Orders'
check 'a goal takes a session as its agent' \
  "$(bash "$root/scripts/goals.sh" "$slog" add 'Orders' --state running --agent session:3f2a-b9 --why 'fix the export' \
    --link https://example.com/t/1 2>&1; bash "$root/scripts/goals.sh" "$slog" list)" 'session:3f2a-b9'
check 'session: with no id is refused' \
  "$(bash "$root/scripts/goals.sh" "$slog" set 'Orders' --agent 'session:' 2>&1)" 'is not an agent id'

# day-claim.sh: shared mode's one day session
DC="$root/scripts/day-claim.sh"
dlogs="$tmp/claim"
check 'the first session to ask claims the day' \
  "$(ORCHESTRATOR_DATE=$TODAY bash "$DC" "$dlogs" claim s-one)" '^day: claimed$'
check 'the claiming session asking again holds it already' \
  "$(ORCHESTRATOR_DATE=$TODAY bash "$DC" "$dlogs" claim s-one)" '^day: mine$'
other="$(ORCHESTRATOR_DATE=$TODAY bash "$DC" "$dlogs" claim s-two)"
check 'a second session is told who holds the day' "$other" '^day: held$'
check 'a second session is told the holder' "$other" '^session: s-one$'
check 'while the pickup runs the log reads missing' "$other" '^log: missing$'
touch "$dlogs/$TODAY.md"
check 'once the pickup opened the log it reads open' \
  "$(ORCHESTRATOR_DATE=$TODAY bash "$DC" "$dlogs" show)" '^log: open$'
check 'a fresh claim with its log open is never taken over' \
  "$(ORCHESTRATOR_DATE=$TODAY bash "$DC" "$dlogs" claim s-two)" '^day: held$'
rm "$dlogs/$TODAY.md"
printf '%s\ts-one\t%s\t\n' "$TODAY" "$(($(date +%s) - 700))" > "$dlogs/.day-session"
check 'a claim older than ten minutes with no log is taken over: its session died mid-pickup' \
  "$(ORCHESTRATOR_DATE=$TODAY bash "$DC" "$dlogs" claim s-two)" '^day: claimed$'
check 'yesterday'"'"'s claim does not hold today' \
  "$(ORCHESTRATOR_DATE=$TOMORROW bash "$DC" "$dlogs" claim s-three)" '^day: claimed$'
closed="$(ORCHESTRATOR_DATE=$TOMORROW bash "$DC" "$dlogs" close s-four)"
check 'a close by another session keeps the holder' "$closed" '^session: s-three$'
check 'a close is stamped with its time' "$closed" '^closed: [0-9]{2}:[0-9]{2}$'
check 'a closed day says so to the next claim' \
  "$(ORCHESTRATOR_DATE=$TOMORROW bash "$DC" "$dlogs" claim s-four)" '^closed: '
reopened="$(ORCHESTRATOR_DATE=$TOMORROW bash "$DC" "$dlogs" reopen s-four)"
check 'a reopen gives the day to the session that reopened it' "$reopened" '^session: s-four$'
check 'a reopened day is no longer closed' "$reopened" '^closed: ' absent
check 'a claim names a session' "$(bash "$DC" "$dlogs" claim 2>&1; echo "exit $?")" '^exit 2$'

# worktree.sh and clean-worktrees.sh: the running plugin's repo gets its worktrees outside it, and worktrees whose
# work went straight to main are cleaned.
gws="$(cd "$tmp" && pwd -P)/gitws"
mkdir -p "$gws/ws" "$gws/bin"
printf '#!/bin/sh\nexit 0\n' > "$gws/bin/gh"; chmod +x "$gws/bin/gh"   # no PR for any branch
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
git init -q --bare -b main "$gws/origin.git"
git clone -q "$gws/origin.git" "$gws/ws/plug" 2>/dev/null
git -C "$gws/ws/plug" commit -q --allow-empty -m base
git -C "$gws/ws/plug" push -q origin main
git -C "$gws/ws/plug" remote set-head origin main
WT="$root/scripts/worktree.sh"
check 'a worktree of the running plugin'"'"'s repo goes next to it' \
  "$(CLAUDE_CODE_PLUGIN_DIRS="$gws/ws/plug" bash "$WT" "$gws/ws/plug" t-1 main t-1)" \
  "^worktree: $gws/ws/plug-wt/t-1 \(new\)$"
check 'a worktree of any other repo stays inside it' \
  "$(env -u CLAUDE_CODE_PLUGIN_DIRS -u CLAUDE_PLUGIN_ROOT bash "$WT" "$gws/ws/plug" t-2 main t-2)" \
  "^worktree: $gws/ws/plug/\.wt-t-2 \(new\)$"
check 'a folder of plugins in a comma list counts too' \
  "$(CLAUDE_CODE_PLUGIN_DIRS="/nonexistent,$gws/ws" bash "$WT" "$gws/ws/plug" t-3 main t-3)" \
  "^worktree: $gws/ws/plug-wt/t-3 \(new\)$"
check 'an existing outside worktree is found again' \
  "$(CLAUDE_CODE_PLUGIN_DIRS="$gws/ws/plug" bash "$WT" "$gws/ws/plug" t-1 main t-1)" \
  "^worktree: $gws/ws/plug-wt/t-1 \(existing\)$"
git -C "$gws/ws/plug-wt/t-1" commit -q --allow-empty -m 't-1 work'
git -C "$gws/ws/plug-wt/t-1" push -q origin HEAD:main
git -C "$gws/ws/plug" fetch -q origin
git -C "$gws/ws/plug/.wt-t-2" commit -q --allow-empty -m 't-2 work, not pushed'
cleaned="$(PATH="$gws/bin:$PATH" bash "$root/scripts/clean-worktrees.sh" --workspace "$gws/ws" 2>&1)"
check 'a worktree whose commits went straight to main is removed' "$cleaned" \
  '^removed  plug-wt/t-1 \(no PR, its commits are in the default branch\)$'
check 'a worktree with unpushed work is kept' "$cleaned" 't-2' absent
check 'a fresh worktree with no commit of its own is kept' "$cleaned" 't-3' absent
check 'the cleanup counts what it removed' "$cleaned" '^worktrees: removed 1, need a decision: 0$'
check 'the outside folder stays while it holds a worktree' "$(ls "$gws/ws/plug-wt")" '^t-3$'
git -C "$gws/ws/plug" worktree remove "$gws/ws/plug-wt/t-3"
CLAUDE_CODE_PLUGIN_DIRS="$gws/ws/plug" bash "$WT" "$gws/ws/plug" t-4 main t-4 > /dev/null
git -C "$gws/ws/plug-wt/t-4" commit -q --allow-empty -m 't-4 work'
git -C "$gws/ws/plug-wt/t-4" push -q origin HEAD:main
git -C "$gws/ws/plug" fetch -q origin
PATH="$gws/bin:$PATH" bash "$root/scripts/clean-worktrees.sh" --workspace "$gws/ws" > /dev/null 2>&1
check 'the outside folder goes with its last worktree' "$([ -e "$gws/ws/plug-wt" ] && echo present || echo gone)" '^gone$'
unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL

# look.sh: one screenshot through chrome-headless-shell, in the theme asked for; never full Chrome.
LOOK="$root/scripts/look.sh"
check 'look.sh wants a url' "$(bash "$LOOK" 2>&1; echo "exit $?")" '^exit 2$'
check 'look.sh wants a size as <width>x<height>' \
  "$(bash "$LOOK" http://x --size 1280 2>&1; echo "exit $?")" '^exit 2$'
check 'look.sh without a headless shell says how to install one, and never falls back to Chrome' \
  "$(ORCHESTRATOR_HEADLESS=/nonexistent bash "$LOOK" http://x 2>&1; echo "exit $?")" \
  'npx @puppeteer/browsers install chrome-headless-shell'
if ls "$HOME"/.cache/puppeteer/chrome-headless-shell/*/chrome-headless-shell-*/chrome-headless-shell > /dev/null 2>&1; then
  printf '%s' '<style>body::after{content:"LIGHT"}@media (prefers-color-scheme: dark){body{background:#000}body::after{content:"DARK"}}</style>' \
    > "$tmp/scheme.html"
  shot="$(bash "$LOOK" "file://$tmp/scheme.html" --dark --size 300x100 --out "$tmp/dark.png" 2>&1)"
  check 'look.sh prints the screenshot it took' "$shot" "^screenshot: .*/dark\.png$"
  bash "$LOOK" "file://$tmp/scheme.html" --light --size 300x100 --out "$tmp/light.png" > /dev/null 2>&1
  check 'look.sh --dark and --light give the page different themes' \
    "$(cmp -s "$tmp/dark.png" "$tmp/light.png" && echo same || echo different)" '^different$'
  check 'look.sh takes the size asked for' "$(sips -g pixelWidth "$tmp/dark.png" 2>/dev/null)" 'pixelWidth: 300'
fi

echo "$passed passed, $failed failed"
[ "$failed" = 0 ]
