FT="$TMP/frozen"
mkdir -p "$FT/intent/pay" "$FT/tests"
git init -q -b pay "$FT"
printf '# Plan: pay\n\n## Files that change\n\n- tests/pay.test.ts\n- tests/test_pay.py\n- tests/pay_test.go\n- tests/PayTest.java\n' > "$FT/intent/pay/plan.md"
git -C "$FT" add -A && git -C "$FT" commit -q -m "docs(plan): add pay plan"

cat > "$FT/tests/pay.test.ts" <<'TS'
import { pay } from '../src/pay';

describe('pay', () => {
  it('keeps the total', () => {
    const total = pay(2);
    expect(total).toBe(2);
  });

  it('keeps the currency', () => {
    expect(pay(2).currency).toBe('THB');
  });
});
TS
cat > "$FT/tests/test_pay.py" <<'PY'
from pay import pay


def test_total():
    total = pay(2)
    assert total == 2


def test_currency():
    assert pay(2).currency == "THB"
PY
printf 'package pay\n\nfunc TestTotal(t *testing.T) {\n\tif Pay(2) != 2 {\n\t\tt.Fatal("total")\n\t}\n}\n' > "$FT/tests/pay_test.go"
printf 'class PayTest {\n  @Test\n  void total() {\n    assertEquals(2, pay(2));\n  }\n}\n' > "$FT/tests/PayTest.java"
git -C "$FT" add -A && git -C "$FT" commit -q -m "test(pay): reproduce the bug"

ft_insert() { LINE=$2 TEXT=$3 perl -pe 'print "$ENV{TEXT}\n" if $. == $ENV{LINE}' "$FT/tests/$1"; [ "$2" -ne 0 ] || printf '%s\n' "$3"; }
ft_write() { send "$HOOKS/dispatch/write.sh" "$FT/tests/$1" "$(ft_insert "$1" "$2" "$3")"; }
ft_commit() { run_bash_hook check-plan-sync.sh "$1" "$FT"; }
ft_reset() { git -C "$FT" reset -q --hard; }

NEW_TS="  it('keeps the order', async () => {
    const order = await pay(3);
    if (!order) return;

    expect(order.id).toBe(3);
  });"
NEW_DESCRIBE="
describe('refund', () => {
  beforeEach(() => {
    reset();
  });

  it('refunds', () => {
    expect(refund(2)).toBe(2);
  });
});"
LONG_TS="  it(
    'keeps a long title',
    async () => {
      expect(pay(3)).toBe(3);
    },
    10_000,
  );

  it.each([
    [1, 1],
    [2, 2],
  ])('pays %i', (given, want) => {
    expect(pay(given)).toBe(want);
  });

  it('pays one', () => expect(pay(1)).toBe(1));
"
NEW_PY="

def test_order():
    assert pay(3).id == 3"
NEW_GO="
func TestOrder(t *testing.T) {
	if Pay(3) != 3 {
		t.Fatal(\"order\")
	}
}"

expect 0 "A new test before a frozen test asked" ft_write pay.test.ts 4 "$NEW_TS$NL"
expect 0 "A new test between frozen tests asked" ft_write pay.test.ts 8 "$NL$NEW_TS"
expect 0 "A new test after the last frozen test asked" ft_write pay.test.ts 12 "$NL$NEW_TS"
expect 0 "A new describe block with its own hook asked" ft_write pay.test.ts 0 "$NEW_DESCRIBE"
expect 0 "New tests in the long, table, and one-line forms asked" ft_write pay.test.ts 4 "$LONG_TS"
expect 0 "A new import for a new test asked" ft_write pay.test.ts 2 "import { refund } from '../src/refund';"
expect 0 "A new Python test asked" ft_write test_pay.py 0 "$NEW_PY"
expect 0 "A new Go test asked" ft_write pay_test.go 0 "$NEW_GO"
expect 0 "An edit that adds a new test asked" run_edit_hook check-test-edit.sh "$FT/tests/pay.test.ts" "  it('keeps the currency'" "$NEW_TS$NL$NL  it('keeps the currency'"

expect_ask "A return inside a frozen test passed" ft_write pay.test.ts 6 "    return;"
jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F "only adds whole new tests" > /dev/null || fail "The ask does not say that a new test needs no question"
expect_ask "A return after a new test passed" ft_write pay.test.ts 6 "    it('x', () => {$NL      y();$NL    });$NL    return;"
expect_ask "A one-line test that skips the next frozen line passed" ft_write pay.test.ts 6 "    !it('x', () => {}) &&"
expect_ask "A one-line test that joins the next frozen line passed" ft_write pay.test.ts 6 "    it('x', () => {}) &&"
expect_ask "A new test that ends by joining the next frozen line passed" ft_write pay.test.ts 6 "    it('x', () => {$NL      y();$NL    }) &&"
expect_ask "A line that closes a frozen test early passed" ft_write pay.test.ts 6 "  });$NL  it('x', () => {"
expect_ask "A mock for the whole file passed" ft_write pay.test.ts 2 "vi.mock('../src/pay');"
expect_ask "A mock for the whole file inside a new test passed" ft_write pay.test.ts 4 "  it('x', () => {$NL    vi.mock('../src/pay');$NL  });"
expect_ask "A hook that runs for the frozen tests passed" ft_write pay.test.ts 4 "  beforeEach(() => {$NL    fake();$NL  });"
expect_ask "An import with no name passed" ft_write pay.test.ts 2 "import './fake-pay';"
expect_ask "A change to a frozen line beside a new test passed" send "$HOOKS/dispatch/write.sh" "$FT/tests/pay.test.ts" "$(ft_insert pay.test.ts 4 "$NEW_TS" | sed 's/toBe(2)/toBe(3)/')"
expect_ask "A removed frozen line beside a new test passed" send "$HOOKS/dispatch/write.sh" "$FT/tests/pay.test.ts" "$(ft_insert pay.test.ts 4 "$NEW_TS" | grep -v 'toBe(2)')"
expect_ask "A new Python test that takes the last line of a frozen test passed" ft_write test_pay.py 6 "def test_order():$NL    total = 2"
expect_ask "A Python test that replaces a frozen test passed" ft_write test_pay.py 0 "$NL${NL}def test_total():$NL    pass"
expect_ask "A Go TestMain passed" ft_write pay_test.go 0 "${NL}func TestMain(m *testing.M) {$NL	m.Run()$NL}"
expect_ask "A new test in a language that the hook does not read passed" ft_write PayTest.java 2 "  @Test$NL  void order() {$NL    assertEquals(3, pay(3));$NL  }"
expect_ask "An edit that does not apply passed" run_edit_hook check-test-edit.sh "$FT/tests/pay.test.ts" 'no such text' "$NEW_TS"
expect 2 "A focused new test in a frozen file passed the skip gate" sh -c 'printf "%s" "$1" | jq -Rs --arg p "$2" "{tool_input:{file_path:\$p, content:.}}" | perl "$3"' sh "$(ft_insert pay.test.ts 4 "$(printf '%s' "$NEW_TS" | sed 's/it(/it.only(/')")" "$FT/tests/pay.test.ts" "$HOOKS/process/suppression.pl"

ft_insert pay.test.ts 4 "$NEW_TS$NL" > "$TMP/added.ts"
cp "$TMP/added.ts" "$FT/tests/pay.test.ts"
expect 0 "A commit -am of a new test asked" ft_commit 'git commit -am "test(pay): add the order case"'
expect 0 "An add and a commit of a new test asked" ft_commit 'git add tests/pay.test.ts && git commit -m "test(pay): add the order case"'
git -C "$FT" add -A
expect 0 "A commit of a staged new test asked" ft_commit 'git commit -m "test(pay): add the order case"'
printf 'weak\n' > "$FT/tests/pay.test.ts"
expect_ask "A weak test on disk hid behind a staged new test" ft_commit 'git commit -am "test(pay): add the order case"'
git -C "$FT" add -A
cp "$TMP/added.ts" "$FT/tests/pay.test.ts"
expect_ask "A weak staged test hid behind a new test on disk" ft_commit 'git commit -m "test(pay): add the order case"'
ft_reset
ft_insert pay.test.ts 4 "$(printf '%s' "$NEW_TS" | sed 's/it(/it.only(/')" > "$TMP/only.ts" && cp "$TMP/only.ts" "$FT/tests/pay.test.ts"
expect_ask "A commit of a focused new test passed" ft_commit 'git commit -am "test(pay): add the order case"'
ft_reset
cp "$TMP/added.ts" "$FT/tests/pay.test.ts"
expect 2 "A new test hid the removal of a frozen test" ft_commit 'git rm tests/test_pay.py && git commit -am "test(pay): add the order case"'
git -C "$FT" commit -qam "test(pay): add the order case"
expect_ask "A new test did not freeze after its commit" ft_write pay.test.ts 6 "      return;"

git -C "$FT" switch -q -c inc-1
git -C "$FT" mv intent/pay intent/old && mkdir "$FT/incidents" && printf '# Lessons\n' > "$FT/incidents/inc-1.md"
git -C "$FT" add -A && git -C "$FT" commit -q -m "docs(incident): add lessons"
expect_ask "A new test on an incident branch passed without the commander" ft_write pay.test.ts 4 "$NEW_TS"
