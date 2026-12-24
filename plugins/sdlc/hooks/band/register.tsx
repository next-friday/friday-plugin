import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import type { Stage } from '../../types/index.d.ts'
import { stageOf } from './stage'
import type { Pull } from './stage'

const stage = atom({ plugin: 'sdlc', key: 'stage' } as const, null, { shape: 'stage-4' })

const REFRESH_MS = 30_000
const GAP = 2
const DOCS = ['--', 'intent', 'incidents']
const BASES = ['origin/main', 'origin/master', 'origin/trunk', 'main', 'master', 'trunk']
const PULL_FIELDS = 'state,isDraft,url,headRefOid,isCrossRepository,mergeCommit,reviewDecision,statusCheckRollup'
const FAILED = ['FAILURE', 'ERROR', 'TIMED_OUT', 'ACTION_REQUIRED', 'STARTUP_FAILURE']

type Check = {
  name?: string
  workflowName?: string
  context?: string
  startedAt?: string
  conclusion?: string
  state?: string
}
type ListedPull = {
  state: string
  isDraft: boolean
  url: string
  headRefOid: string
  isCrossRepository: boolean
  mergeCommit: { oid: string } | null
  reviewDecision: string
  statusCheckRollup: Check[]
}

const needOf = ({ reviewDecision, statusCheckRollup }: ListedPull): Pull['need'] => {
  const byStart = [...statusCheckRollup].sort((a, b) => (a.startedAt ?? '').localeCompare(b.startedAt ?? ''))
  const latest = new Map(
    byStart.map(check => [check.context ?? `${check.workflowName}/${check.name}`, check.conclusion ?? check.state ?? '']),
  )
  if ([...latest.values()].some(result => FAILED.includes(result))) return 'checks'
  if (reviewDecision === 'CHANGES_REQUESTED') return 'changes'
  return reviewDecision === 'REVIEW_REQUIRED' ? 'review' : undefined
}

const load = async ($: EngineInterface): Promise<Stage | null> => {
  const run = (cwd: string, ...argv: string[]) => $.process.run(argv, { cwd, timeoutMs: 5000 })
  const git = async (cwd: string, ...args: string[]) => {
    const ran = await run(cwd, 'git', ...args)
    return ran.exitCode === 0 ? ran.stdout.trim() : ''
  }
  const root = await git(await $.session.cwd(), 'rev-parse', '--show-toplevel')
  if (root === '') return null
  if ((await git(root, 'ls-files', '-co', '--exclude-standard', '--', 'sdlc.yml')) === '') return null

  const lines = async (...args: string[]) =>
    (await git(root, '-c', 'core.quotePath=false', ...args)).split('\n').filter(line => line !== '')
  const [branch, remoteHead, refs] = await Promise.all([
    git(root, 'symbolic-ref', '--short', '-q', 'HEAD'),
    git(root, 'symbolic-ref', '--short', '-q', 'refs/remotes/origin/HEAD'),
    lines('for-each-ref', '--format=%(refname:short)', 'refs/remotes/origin', 'refs/heads'),
  ])
  const baseRef = [remoteHead, ...BASES].find(ref => ref !== '' && refs.includes(ref))
  if (baseRef === undefined || branch === '' || (await git(root, 'merge-base', baseRef, 'HEAD')) === '') return null

  const remote = `origin/${branch}`
  const hasRemote = refs.includes(remote)
  const [head, onBase, tree, changed, differs, edited, unpushed, inReview, counts] = await Promise.all([
    lines('ls-tree', '-r', '--name-only', 'HEAD', ...DOCS),
    lines('ls-tree', '-r', '--name-only', baseRef, ...DOCS),
    lines('ls-files', '-co', '--exclude-standard', ...DOCS),
    lines('diff', '--name-only', `${baseRef}...HEAD`, '--'),
    lines('diff', '--name-only', baseRef, 'HEAD', '--'),
    lines('diff', '--name-only', 'HEAD', ...DOCS),
    hasRemote ? lines('diff', '--name-only', `${remote}...HEAD`, ...DOCS) : null,
    hasRemote ? lines('diff', '--name-only', baseRef, remote, ...DOCS) : null,
    hasRemote ? git(root, 'rev-list', '--left-right', '--count', `HEAD...${remote}`) : '',
  ])
  const open = changed.filter(path => differs.includes(path))
  const isCode = (path: string) => !/^(intent|incidents)\//.test(path)
  const isRevised = (path: string) => unpushed === null || unpushed.includes(path) || inReview?.includes(path) === true

  const findPull = async (): Promise<Pull | null | undefined> => {
    const ran = await run(root, 'gh', 'pr', 'list', '--head', branch, '--state', 'all', '--limit', '5', '--json', PULL_FIELDS)
    if (ran.exitCode !== 0) return undefined
    const listed = JSON.parse(ran.stdout) as ListedPull[]
    const pulls = listed.filter(pull => !pull.isCrossRepository)
    const live = pulls.find(pull => pull.state === 'OPEN')
    if (live !== undefined) return { state: live.isDraft ? 'draft' : 'open', url: live.url, need: needOf(live) }
    const holds = async (older: string, newer: string) =>
      (await run(root, 'git', 'merge-base', '--is-ancestor', older, newer)).exitCode === 0
    for (const { state, url, headRefOid } of pulls) {
      if (await holds('HEAD', headRefOid)) return { state: state === 'MERGED' ? 'merged' : 'closed', url }
    }
    for (const { mergeCommit } of pulls) {
      if (mergeCommit !== null && !(await holds(mergeCommit.oid, baseRef))) return undefined
    }
    return listed.length > pulls.length ? undefined : null
  }

  const hasDocs = [...head, ...tree].length > 0
  return stageOf({
    branch,
    base: baseRef.replace(/^origin\//, ''),
    head,
    onBase,
    tree,
    revised: open.filter(isRevised),
    unpushed: unpushed ?? head,
    edited,
    code: open.some(isCode) ? 'open' : changed.some(isCode) ? 'merged' : 'none',
    isAhead: /^[1-9]/.test(counts),
    isBehind: /^0\t[1-9]/.test(counts),
    pull: hasDocs && open.length > 0 ? await findPull().catch(() => undefined) : undefined,
  })
}

const refresh = async ($: EngineInterface) => {
  const now = await load($).catch(() => undefined)
  if (now === undefined) return
  const shown = await read($, stage)
  if (JSON.stringify(now) !== JSON.stringify(shown)) await update($, stage, () => now)
}

export const register: Register = on => {
  let isTicking = false

  on('session.start', async ($, e, next) => {
    const started = await next(e)
    await refresh($)
    if (!isTicking) $.clock.every(REFRESH_MS, () => refresh($))
    isTicking = true
    return started
  })

  on('turn.complete', async ($, e, next) => {
    const done = await next(e)
    if (e.agentId === undefined) await refresh($)
    return done
  })

  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    const now = await read($, stage)
    if (e.props.hasSurvey || now === null) return next(e)

    const { Box, Button, Text } = $.ui.resolve(e)
    const { isScreenReader } = await $.session.info()
    const { action, isWaiting, note, steps, url } = now
    const fill = async () => {
      if (action === undefined) return
      const draft = (await $.prompt.read()).text.trim()
      if (draft === action.text.trim()) return
      if (draft !== '') {
        $.ui.toast('The prompt box has a draft. Clear it first.')
        return
      }
      const { isFilled } = await $.prompt.fill({ text: action.text })
      if (!isFilled) $.ui.toast(`Type this in the prompt box: ${action.text.trim()}`)
    }
    const checkMerge = async () => {
      const isFetched = await $.process
        .run(['git', 'fetch', 'origin'], { env: { GIT_TERMINAL_PROMPT: '0' } })
        .then(ran => ran.exitCode === 0, () => false)
      if (!isFetched) {
        $.ui.toast('The merge check failed. Run git fetch origin to see the error.')
        return
      }
      await refresh($)
      if ((await read($, stage))?.isWaiting) {
        $.ui.toast(`The ${now.now} is not merged yet. If its pull request is closed or missing, run /sdlc:help.`)
      }
    }

    const viewPull = async () => {
      if (url === undefined) return
      const isOpened = await $.process.run(['gh', 'pr', 'view', url, '--web']).then(ran => ran.exitCode === 0, () => false)
      if (!isOpened) $.ui.toast(`The browser did not open. The pull request is at ${url}`)
    }

    const title = (name: string) => name.charAt(0).toUpperCase() + name.slice(1)
    const label = url !== undefined ? 'View pull request' : isWaiting ? 'Check if merged' : action?.label
    const words = [...steps.map(step => `○ ${step.name}`), note, label].filter(word => word !== undefined)
    const isNarrow = words.join(' '.repeat(GAP + 1)).length + 4 > e.props.bodyColumns
    const done = steps.filter(step => step.isDone).length
    const suffix = note === undefined ? '' : ` · ${note}`

    return (
      <Box
        flexDirection="row"
        alignItems="center"
        columnGap={GAP}
        width={e.surface === 'terminal' ? e.props.bodyColumns : undefined}
      >
        {isNarrow && done > 0 && (
          <Text color="success">{isScreenReader ? `${done} of ${steps.length} steps completed` : `✓ ${done}/${steps.length} done`}</Text>
        )}
        {steps
          .filter(step => !isNarrow || step.name === now.now)
          .map(step => {
            const name = title(step.name)
            if (step.name === now.now) {
              return (
                <Box flexShrink={1}>
                  <Text wrap="truncate-end">
                    <Text color={step.isDone ? 'success' : 'warning'}>
                      {isScreenReader ? (step.isDone ? 'Completed: ' : 'Current step: ') : step.isDone ? '✓ ' : '● '}
                    </Text>
                    <Text weight="medium" color={step.isDone ? 'success' : 'warning'}>
                      {name}
                    </Text>
                    {suffix}
                  </Text>
                </Box>
              )
            }
            if (step.isDone) return <Text color="success">{isScreenReader ? `Completed: ${name}` : `✓ ${name}`}</Text>
            return <Text dimColor>{isScreenReader ? `Not started: ${name}` : `○ ${name}`}</Text>
          })}
        <Box flexGrow={1} />
        {label !== undefined && (url !== undefined || !e.props.isWorking) && (
          <Box flexShrink={0}>
            <Button
              key="next"
              variant="primary"
              label={label}
              onPress={url !== undefined ? viewPull : isWaiting ? checkMerge : fill}
            >
              <Text size="caption">{label}</Text>
            </Button>
          </Box>
        )}
      </Box>
    )
  })
}
