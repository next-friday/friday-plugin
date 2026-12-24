import type { On, SessionInfo } from 'claude-code'
import { expect, mock, test } from 'claude-code/testing'
import type { Engine } from 'claude-code/testing'

import { stageOf } from '../../hooks/band/stage'
import type { Pull, Repo } from '../../hooks/band/stage'

const file = (name: string) => `intent/pay-status/${name}.md`
const [INTENT, SPEC, PLAN] = [file('intent'), file('spec'), file('plan')]
const ALL = [INTENT, SPEC, PLAN]
const URL = 'https://github.com/acme/shop/pull/7'
const pull = (state: Pull['state']): Pull => ({ state, url: URL })

const at = (repo: Partial<Repo>) => {
  const stage = stageOf({
    branch: 'pay-status',
    base: 'main',
    head: [],
    onBase: [],
    tree: [],
    revised: [],
    unpushed: [],
    edited: [],
    code: 'none',
    isAhead: false,
    isBehind: false,
    pull: undefined,
    ...repo,
  })
  if (stage === null) return null
  const steps = stage.steps.map(step => (step.isDone ? '+' : step.name === stage.now ? '*' : '') + step.name).join(' ')
  const next = stage.url ?? (stage.isWaiting ? 'check' : stage.action?.label)
  return [steps, stage.note, next].filter(part => part !== undefined).join(' | ')
}

test('each document names its state and its next action', async () => {
  expect(at({ base: null })).toBe(null)
  expect(at({ branch: null })).toBe(null)
  expect(at({ branch: 'main', head: ALL })).toBe(null)
  expect(at({})).toBe('*intent spec plan build | Not started | Insert /sdlc:intent')
  expect(at({ code: 'open' })).toBe(null)
  expect(at({ tree: [INTENT] })).toBe('*intent spec plan build | Not committed | Ask Claude to create pull request')
  expect(at({ head: [INTENT], unpushed: [INTENT] })).toBe('*intent spec plan build | Not pushed | Ask Claude to create pull request')
  expect(at({ head: [INTENT], pull: null })).toBe('*intent spec plan build | No pull request | Ask Claude to create pull request')
  expect(at({ head: [INTENT], pull: pull('draft') })).toBe(`*intent spec plan build | Draft pull request | ${URL}`)
  expect(at({ head: [INTENT], pull: pull('open') })).toBe(`*intent spec plan build | Waiting for product owner | ${URL}`)
  expect(at({ head: [INTENT], pull: pull('closed') })).toBe('*intent spec plan build | Pull request closed | Insert /sdlc:help')
  expect(at({ head: [INTENT] })).toBe('*intent spec plan build | Pushed, not merged | check')
  expect(at({ head: [INTENT], pull: pull('merged') })).toBe('+intent *spec plan build | Not started | Insert /sdlc:spec')
  expect(at({ head: [INTENT, SPEC], onBase: [INTENT, SPEC] })).toBe('+intent +spec *plan build | Not started | Insert /sdlc:plan')
  expect(at({ head: [INTENT, SPEC], onBase: [INTENT, SPEC], tree: ALL })).toBe(
    '+intent +spec *plan build | Not committed | Insert /sdlc:plan',
  )
})

test('the build step follows the code and its pull request', async () => {
  const ready = { head: ALL, onBase: [INTENT, SPEC] }
  expect(at(ready)).toBe('+intent +spec +plan *build | No code committed | Insert /sdlc:build')
  expect(at({ head: [PLAN] })).toBe('+plan *build | No code committed | Insert /sdlc:build')
  const coded = { ...ready, code: 'open' as const }
  expect(at({ ...coded, pull: null })).toBe('+intent +spec +plan *build | Code committed | Insert /sdlc:build')
  expect(at({ ...coded, pull: pull('open') })).toBe(`+intent +spec +plan *build | Waiting for merge | ${URL}`)
  expect(at({ ...coded, pull: pull('closed') })).toBe('+intent +spec +plan *build | Pull request closed | Insert /sdlc:help')
  expect(at({ ...coded, pull: pull('merged') })).toBe('+intent +spec +plan +build | Merged | Insert /sdlc:help')
  expect(at({ ...ready, code: 'merged' })).toBe('+intent +spec +plan +build | Merged | Insert /sdlc:help')
  expect(at({ head: ALL, onBase: ALL })).toBe('+intent +spec +plan *build | No unmerged code | Insert /sdlc:help')
})

test('an open pull request names what blocks it', async () => {
  const blocked = (need: Pull['need']): Pull => ({ ...pull('open'), need })
  const building = { head: ALL, onBase: [INTENT, SPEC], code: 'open' as const }
  const row = '+intent +spec +plan *build'
  expect(at({ ...building, pull: blocked('checks') })).toBe(`${row} | Checks failing | Ask Claude to fix checks`)
  expect(at({ ...building, pull: blocked('changes') })).toBe(`${row} | Changes requested | Ask Claude to make changes`)
  expect(at({ ...building, isAhead: true, pull: blocked('checks') })).toBe(`${row} | Not pushed | Ask Claude to push`)
  expect(at({ ...building, pull: blocked('review') })).toBe(`${row} | Waiting for review | ${URL}`)
  expect(at({ head: [INTENT], pull: blocked('checks') })).toBe(
    '*intent spec plan build | Checks failing | Ask Claude to fix checks',
  )
  expect(at({ head: [INTENT], unpushed: [INTENT], pull: blocked('checks') })).toBe(
    '*intent spec plan build | Not pushed | Ask Claude to push',
  )
  expect(at({ head: [INTENT], edited: [INTENT], pull: pull('open') })).toBe(
    '*intent spec plan build | Not committed | Ask Claude to commit and push',
  )
})

test('a changed document reopens its step only before the plan', async () => {
  const accepted = { head: [INTENT, SPEC], onBase: [INTENT, SPEC] }
  expect(at({ ...accepted, edited: [SPEC] })).toBe('+intent *spec plan build | Not committed | Ask Claude to create pull request')
  expect(at({ ...accepted, revised: [SPEC], unpushed: [SPEC] })).toBe('+intent *spec plan build | Not pushed | Ask Claude to create pull request')
  const building = { head: ALL, onBase: [INTENT, SPEC], code: 'open' as const }
  expect(at({ ...building, edited: [SPEC] })).toBe('+intent +spec +plan *build | Code committed | Insert /sdlc:build')
  expect(at({ ...building, revised: [SPEC] })).toBe('+intent +spec +plan *build | Code committed | Insert /sdlc:build')
})

test('a branch behind origin asks for a pull before new work', async () => {
  expect(at({ head: [INTENT], onBase: [INTENT], isBehind: true })).toBe(
    '+intent *spec plan build | Origin has newer commits | Ask Claude to pull',
  )
  expect(at({ head: [INTENT], isBehind: true, pull: pull('open') })).toBe(
    `*intent spec plan build | Waiting for product owner | ${URL}`,
  )
})

test('a stale branch asks for a pull before a commit', async () => {
  const stale = '| Origin has newer commits | Ask Claude to pull'
  expect(at({ tree: [INTENT], isBehind: true })).toBe(`*intent spec plan build ${stale}`)
  expect(at({ head: ALL, onBase: [INTENT, SPEC], code: 'open', isBehind: true })).toBe(
    `+intent +spec +plan *build ${stale}`,
  )
})

test('other branch shapes keep one step', async () => {
  const incident = 'incidents/pay-status.md'
  expect(at({ tree: [incident] })).toBe('*incident | Not committed | Ask Claude to create pull request')
  expect(at({ head: [incident], pull: pull('open') })).toBe(`*incident | Waiting for merge | ${URL}`)
  expect(at({ head: [incident], onBase: [incident] })).toBe('+incident | Merged | Insert /sdlc:help')
  expect(at({ branch: 'pay-status-api', head: ALL, onBase: ALL })).toBe(
    '*build | Uses the plan of pay-status | Insert /sdlc:help',
  )
  expect(at({ branch: 'feat/tax', head: ['intent/feat/tax/intent.md'] })).toBe(
    '*intent | Folder in wrong place | Ask Claude to move it',
  )
  expect(at({ branch: 'feat/tax', head: ['intent/feat-tax/intent.md'] })).toBe(
    '*intent spec plan build | Pushed, not merged | check',
  )
})

const BAND = {
  plugin: 'sdlc',
  component: 'AbovePrompt',
  props: {
    hasSurvey: false,
    isCollapsed: false,
    isWorking: false,
    maxRows: 10,
    bodyColumns: 100,
    scroll: { offset: 0, bodyRows: 10 },
    view: {},
  },
} as const

type World = {
  branch: string
  remoteHead: string
  refs: Record<string, string[]>
  tree: string[]
  diffs: Record<string, string>
  counts: string
  hasMergeBase: boolean
  pulls: object[] | null
  holdsHead: boolean
  holdsMerge: boolean
  isSlow: boolean
  fetch: () => boolean
}

const setUp = async ($: Engine, on: On, start: Partial<World> = {}, isScreenReader = false) => {
  const world: World = {
    branch: 'pay-status',
    remoteHead: 'origin/main',
    refs: { 'origin/main': [], 'origin/pay-status': [], HEAD: [] },
    tree: ['sdlc.yml'],
    diffs: {},
    counts: '0\t0',
    hasMergeBase: true,
    pulls: null,
    holdsHead: true,
    holdsMerge: true,
    isSlow: false,
    fetch: () => true,
    ...start,
  }
  const box = { draft: '', isOpen: true, filled: [] as string[], toasts: [] as string[] }
  const calls: string[] = []
  const answer = (argv: readonly string[]): string | undefined => {
    if (argv[0] === 'gh') return world.pulls === null ? undefined : JSON.stringify(world.pulls)
    const args = argv.slice(argv[1] === '-c' ? 3 : 1)
    const line = args.join(' ')
    const paths = args.slice(args.indexOf('--') + 1)
    const under = (files: string[] | undefined) =>
      files?.filter(name => paths.some(path => name === path || name.startsWith(`${path}/`))).join('\n')
    if (line === 'fetch origin') return world.fetch() ? '' : undefined
    if (line === 'rev-parse --show-toplevel') return '/repo'
    if (line === 'symbolic-ref --short -q HEAD') return world.branch
    if (line === 'symbolic-ref --short -q refs/remotes/origin/HEAD') return world.remoteHead
    if (line.startsWith('merge-base --is-ancestor HEAD')) return world.holdsHead ? '' : undefined
    if (line.startsWith('merge-base --is-ancestor')) return world.holdsMerge ? '' : undefined
    if (args[0] === 'merge-base') return world.hasMergeBase ? 'abc' : undefined
    if (args[0] === 'rev-list') return world.counts
    if (args[0] === 'for-each-ref') return Object.keys(world.refs).join('\n')
    if (args[0] === 'ls-files') return under(world.tree)
    if (args[0] === 'ls-tree') return under(world.refs[args[3] ?? ''])
    if (args[0] === 'diff') return world.diffs[args.slice(2, args.indexOf('--')).join(' ')] ?? ''
    return undefined
  }
  const clock = mock.clock(on)
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('session.cwd', () => ({ value: '/repo' }))
  on('session.info', () => ({ value: { isScreenReader } as SessionInfo }))
  on('process.run', (_, e) => {
    calls.push(e.argv.join(' '))
    if (world.isSlow) throw new Error('timed out')
    const stdout = answer(e.argv)
    return {
      value: {
        exitCode: stdout === undefined ? 1 : 0,
        stdout: stdout ?? '',
        stderr: '',
        isStdoutTruncated: false,
        isStderrTruncated: false,
      },
    }
  })
  on('prompt.read', () => ({ value: { text: box.draft, cursor: 0 } }))
  on('prompt.fill', (_, e) => {
    if (box.isOpen) box.filled.push(e.text)
    return { isFilled: box.isOpen }
  })
  on('ui.toast', (_, e) => {
    box.toasts.push(JSON.stringify(e))
    return { value: undefined }
  })
  await $.session.start({ cwd: '/repo', surface: 'desktop', isInteractive: true })
  return { world, box, calls, clock }
}

const REVIEW = {
  refs: { 'origin/main': [INTENT], 'origin/pay-status': [INTENT, SPEC], HEAD: [INTENT, SPEC] },
  diffs: { 'origin/main...HEAD': SPEC, 'origin/main HEAD': SPEC, 'origin/main origin/pay-status': SPEC },
}
const listed = (state: string, more: object = {}) => ({
  state,
  isDraft: false,
  url: URL,
  headRefOid: 'def',
  isCrossRepository: false,
  mergeCommit: null,
  reviewDecision: '',
  statusCheckRollup: [],
  ...more,
})

test('the row reads the pull request of the branch', async ($, on) => {
  const { world, clock } = await setUp($, on, { ...REVIEW, pulls: [listed('OPEN')] })
  const row = async (text: RegExp, label?: string) => {
    await clock.advance(30_000)
    const ui = await $.ui.mount({ ...BAND, surface: 'desktop' })
    expect(await ui.find({ type: 'Text', text })).toBeDefined()
    expect((await ui.find({ key: 'next' }))?.text).toBe(label)
    await ui.unmount()
  }
  await row(/● Spec · Waiting for product owner/, 'View pull request')

  world.pulls = [listed('OPEN', { isCrossRepository: true })]
  await row(/● Spec · Pushed, not merged/, 'Check if merged')

  const ran = (conclusion: string, startedAt: string) => ({ name: 'check', workflowName: 'ci', conclusion, startedAt })
  const [first, second] = ['2026-01-01T00:00:00Z', '2026-01-01T01:00:00Z']
  world.pulls = [listed('OPEN', { statusCheckRollup: [ran('FAILURE', second), ran('SUCCESS', first)] })]
  await row(/● Spec · Checks failing/, 'Ask Claude to fix checks')

  world.pulls = [listed('OPEN', { statusCheckRollup: [ran('SUCCESS', second), ran('FAILURE', first)] })]
  await row(/● Spec · Waiting for product owner/, 'View pull request')

  world.pulls = [listed('OPEN', { reviewDecision: 'CHANGES_REQUESTED' })]
  await row(/● Spec · Changes requested/, 'Ask Claude to make changes')

  world.pulls = [listed('CLOSED')]
  await row(/● Spec · Pull request closed/, 'Insert /sdlc:help')

  world.pulls = [listed('MERGED')]
  await row(/✓ Spec/, 'Insert /sdlc:plan')

  world.holdsHead = false
  await row(/● Spec · No pull request/, 'Ask Claude to create pull request')

  world.pulls = [listed('MERGED', { mergeCommit: { oid: 'fed' } })]
  await row(/● Spec · No pull request/, 'Ask Claude to create pull request')

  world.holdsMerge = false
  await row(/● Spec · Pushed, not merged/, 'Check if merged')

  world.isSlow = true
  await row(/● Spec · Pushed, not merged/, 'Check if merged')
  world.isSlow = false

  world.pulls = null
  await row(/● Spec · Pushed, not merged/, 'Check if merged')
})

test('View pull request opens the browser, also while Claude works', async ($, on) => {
  const { world, box, calls } = await setUp($, on, { ...REVIEW, pulls: [listed('OPEN')] })
  const ui = await $.ui.mount({ ...BAND, surface: 'desktop', props: { ...BAND.props, isWorking: true } })
  await ui.press({ key: 'next' })
  expect(calls.at(-1)).toBe(`gh pr view ${URL} --web`)
  expect(box.toasts).toEqual([])
  expect(box.filled).toEqual([])

  world.pulls = null
  await ui.press({ key: 'next' })
  expect(box.toasts[0]).toMatch(/did not open.*pull\/7/)
  await ui.unmount()
})

test('Check if merged fetches and moves the row on', async ($, on) => {
  const { world, box } = await setUp($, on, { ...REVIEW, fetch: () => false })
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  await ui.press({ key: 'next' })
  expect(box.toasts[0]).toMatch(/Run git fetch origin/)

  world.fetch = () => true
  await ui.press({ key: 'next' })
  expect(box.toasts[1]).toMatch(/spec is not merged yet.*closed or missing.*sdlc:help/)

  world.fetch = () => {
    world.refs['origin/main'] = [INTENT, SPEC]
    world.diffs = {}
    return true
  }
  await ui.press({ key: 'next' })
  expect(box.toasts.length).toBe(2)
  expect(box.filled).toEqual([])
  await ui.unmount()
  const after = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect((await after.find({ key: 'next' }))?.text).toBe('Insert /sdlc:plan')
  await after.unmount()
})

test('each step has its own mark and color', async ($, on) => {
  await setUp($, on, REVIEW)
  const ui = await $.ui.mount({ ...BAND, surface: 'desktop' })
  expect((await ui.find({ type: 'Text', text: /^✓ Intent$/ }))?.props.color).toBe('success')
  expect((await ui.find({ type: 'Text', text: /^● $/ }))?.props.color).toBe('warning')
  expect((await ui.find({ type: 'Text', text: /^Spec$/ }))?.props.color).toBe('warning')
  expect((await ui.find({ type: 'Text', text: /^○ Plan$/ }))?.props.dimColor).toBe(true)
  expect((await ui.find({ key: 'next' }))?.props.variant).toBe('primary')
  await ui.unmount()
})

test('a merged build is green', async ($, on) => {
  await setUp($, on, {
    refs: { 'origin/main': ALL, HEAD: ALL },
    diffs: { 'origin/main...HEAD': 'src/pay.ts' },
  })
  const ui = await $.ui.mount({ ...BAND, surface: 'desktop' })
  expect((await ui.find({ type: 'Text', text: /^Build$/ }))?.props.color).toBe('success')
  expect(await ui.find({ type: 'Text', text: /✓ Build · Merged/ })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: /●/ })).toBe(undefined)
  await ui.unmount()
})

test('a screen reader gets words for the marks', async ($, on) => {
  await setUp($, on, REVIEW, true)
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ type: 'Text', text: /^Completed: Intent$/ })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: /^Current step: Spec · Pushed, not merged$/ })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: /^Not started: Plan$/ })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: /[✓●○]/ })).toBe(undefined)
  await ui.unmount()
})

test('a narrow row keeps the count and the current step', async ($, on) => {
  await setUp($, on, REVIEW)
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal', props: { ...BAND.props, bodyColumns: 50 } })
  expect((await ui.find({ type: 'Text', text: /^✓ 1\/4 done$/ }))?.props.color).toBe('success')
  expect(await ui.find({ type: 'Text', text: /● Spec · Pushed, not merged/ })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: /Intent|Plan|Build/ })).toBe(undefined)
  expect((await ui.find({ key: 'next' }))?.text).toBe('Check if merged')
  await ui.unmount()
})

test('a narrow row counts a merged build', async ($, on) => {
  await setUp($, on, { refs: { 'origin/main': ALL, HEAD: ALL }, diffs: { 'origin/main...HEAD': 'src/pay.ts' } })
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal', props: { ...BAND.props, bodyColumns: 50 } })
  expect(await ui.find({ type: 'Text', text: /^✓ 4\/4 done$/ })).toBeDefined()
  await ui.unmount()
})

test('a repository that git cannot compare draws nothing', async ($, on) => {
  const { world, clock } = await setUp($, on, { refs: { 'origin/develop': [INTENT], HEAD: [INTENT] }, remoteHead: '' })
  const isHidden = async () => {
    await clock.advance(30_000)
    const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
    expect(await ui.find({ key: 'next' })).toBe(undefined)
    await ui.unmount()
  }
  await isHidden()
  world.remoteHead = 'origin/gone'
  await isHidden()
  world.remoteHead = 'origin/develop'
  world.hasMergeBase = false
  await isHidden()
})

test('a repository with no sdlc.yml draws nothing and stops early', async ($, on) => {
  const { calls } = await setUp($, on, { tree: [INTENT] })
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ key: 'next' })).toBe(undefined)
  expect(calls.length).toBe(2)
  await ui.unmount()
})

test('the row asks GitHub only when the branch holds unmerged work', async ($, on) => {
  const { world, calls, clock } = await setUp($, on, { refs: { 'origin/main': [INTENT], HEAD: [INTENT] } })
  expect(calls.some(call => call.startsWith('gh '))).toBe(false)
  world.refs = REVIEW.refs
  world.diffs = REVIEW.diffs
  await clock.advance(30_000)
  expect(calls.some(call => call.startsWith('gh pr list --head pay-status '))).toBe(true)
})

test('the button fills an empty prompt box and keeps a draft', async ($, on) => {
  const { box } = await setUp($, on, { refs: { 'origin/main': [INTENT], HEAD: [INTENT] } })
  for (const surface of ['terminal', 'desktop'] as const) {
    Object.assign(box, { draft: '', filled: [], toasts: [] })
    const ui = await $.ui.mount({ ...BAND, surface })
    await ui.press({ key: 'next' })
    expect(box.filled).toEqual(['/sdlc:spec '])

    box.draft = '/sdlc:spec '
    await ui.press({ key: 'next' })
    expect(box.toasts).toEqual([])

    box.draft = 'my text'
    await ui.press({ key: 'next' })
    expect(box.filled.length).toBe(1)
    expect(box.toasts[0]).toMatch(/has a draft/)

    Object.assign(box, { draft: '', isOpen: false })
    await ui.press({ key: 'next' })
    expect(box.toasts[1]).toMatch(/Type this in the prompt box: \/sdlc:spec/)
    box.isOpen = true
    await ui.unmount()
  }
  const busy = await $.ui.mount({ ...BAND, surface: 'desktop', props: { ...BAND.props, isWorking: true } })
  expect(await busy.find({ type: 'Text', text: /✓ Intent/ })).toBeDefined()
  expect(await busy.find({ key: 'next' })).toBe(undefined)
  await busy.unmount()
})
