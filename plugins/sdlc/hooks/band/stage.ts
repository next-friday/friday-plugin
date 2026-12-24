import type { Stage } from '../../types/index.d.ts'

export type Pull = {
  state: 'open' | 'draft' | 'closed' | 'merged'
  url: string
  need?: 'checks' | 'changes' | 'review'
}

export type Repo = {
  branch: string | null
  base: string | null
  head: string[]
  onBase: string[]
  tree: string[]
  revised: string[]
  unpushed: string[]
  edited: string[]
  code: 'none' | 'open' | 'merged'
  isAhead: boolean
  isBehind: boolean
  pull: Pull | null | undefined
}

const DOCS = ['intent', 'spec', 'plan'] as const

const insert = (command: string) => ({ action: { label: `Insert ${command}`, text: `${command} ` } })
const ask = (verb: string, text: string) => ({ action: { label: `Ask Claude to ${verb}`, text } })
const HELP = insert('/sdlc:help')
const PULL = { note: 'Origin has newer commits', ...ask('pull', 'Pull the latest commits of this branch.') }

export const stageOf = (repo: Repo): Stage | null => {
  const { branch, base, head, onBase, tree, revised, unpushed, edited, code, isAhead, isBehind, pull } = repo
  if (branch === null || base === null || branch === base) return null

  const own = branch.replaceAll('/', '-')
  const known = [...head, ...tree]
  const isMerged = pull?.state === 'merged'

  const inReview = (owner?: string): Omit<Stage, 'steps' | 'now'> | null => {
    if (pull?.need === 'checks') {
      return { note: 'Checks failing', ...ask('fix checks', `Fix the failing checks of ${pull.url}.`) }
    }
    if (pull?.need === 'changes') {
      return { note: 'Changes requested', ...ask('make changes', `Make the changes that the review of ${pull.url} requests.`) }
    }
    if (pull?.state === 'open') {
      return { note: `Waiting for ${owner ?? (pull.need === 'review' ? 'review' : 'merge')}`, url: pull.url }
    }
    if (pull?.state === 'draft') return { note: 'Draft pull request', url: pull.url }
    if (pull?.state === 'closed') return { note: 'Pull request closed', ...HELP }
    return null
  }
  const isListed = pull?.state === 'open' || pull?.state === 'draft'
  const progress = (path: string, owner?: string): Omit<Stage, 'steps' | 'now'> => {
    if (!head.includes(path) || edited.includes(path)) {
      if (isBehind) return PULL
      const next = isListed
        ? ask('commit and push', `Commit ${path} and push the branch.`)
        : ask('create pull request', `Commit ${path}, push the branch, and create its pull request if none is open.`)
      return { note: 'Not committed', ...next }
    }
    if (unpushed.includes(path)) {
      const next = isListed
        ? ask('push', 'Push the branch.')
        : ask('create pull request', `Push the branch, and create a pull request for ${path} if none is open.`)
      return { note: 'Not pushed', ...next }
    }
    if (pull === null) {
      return { note: 'No pull request', ...ask('create pull request', `Create the pull request for ${path}.`) }
    }
    return inReview(owner) ?? { note: 'Pushed, not merged', isWaiting: true }
  }
  const isAccepted = (path: string, isSettled = false) => {
    if (isMerged && head.includes(path) && !edited.includes(path)) return true
    return onBase.includes(path) && (isSettled || (!revised.includes(path) && !edited.includes(path)))
  }

  const hasOwn = known.some(path => path.startsWith(`intent/${own}/`))
  const incident = `incidents/${own}.md`
  if (!hasOwn && known.includes(incident)) {
    const isDone = isAccepted(incident)
    const rest = isDone ? { note: 'Merged', ...HELP } : progress(incident)
    return { steps: [{ name: 'incident', isDone }], now: 'incident', ...rest }
  }

  if (!hasOwn && known.some(path => path.startsWith(`intent/${branch}/`))) {
    const text = `Move intent/${branch} to intent/${own}`
    return { steps: [{ name: 'intent', isDone: false }], now: 'intent', note: 'Folder in wrong place', ...ask('move it', `${text}.`) }
  }

  let slug = own
  while (!hasOwn && slug.includes('-') && !head.includes(`intent/${slug}/plan.md`)) {
    slug = slug.slice(0, slug.lastIndexOf('-'))
  }
  if (!hasOwn && !head.includes(`intent/${slug}/plan.md`)) slug = own
  if (slug !== own) {
    return { steps: [{ name: 'build', isDone: false }], now: 'build', note: `Uses the plan of ${slug}`, ...HELP }
  }

  const at = (name: string) => `intent/${slug}/${name}.md`
  const hasPlan = head.includes(at('plan'))
  const latest = [...DOCS].reverse().find(name => known.includes(at(name)) || onBase.includes(at(name)))
  if (latest === undefined && code !== 'none') return null

  const waiting = DOCS.find(name => name !== 'plan' && known.includes(at(name)) && !isAccepted(at(name), hasPlan))
  const isDone = (name: string) => (name === 'plan' ? hasPlan && waiting === undefined : isAccepted(at(name), hasPlan))
  const isBuilt = hasPlan && waiting === undefined && (code === 'merged' || (code === 'open' && isMerged))
  const steps = [
    ...DOCS.filter(name => latest !== 'plan' || known.includes(at(name)) || onBase.includes(at(name))).map(name => ({
      name,
      isDone: isDone(name),
    })),
    { name: 'build', isDone: isBuilt },
  ]
  const start = (now: string): Stage => {
    if (isBehind) return { steps, now, ...PULL }
    return { steps, now, note: now === 'build' ? 'No code committed' : 'Not started', ...insert(`/sdlc:${now}`) }
  }

  if (latest === undefined) return start('intent')
  if (waiting !== undefined) return { steps, now: waiting, ...progress(at(waiting), 'product owner') }
  if (latest === 'intent') return start('spec')
  if (latest === 'spec') return start('plan')
  if (!hasPlan) return { steps, now: 'plan', ...(isBehind ? PULL : { note: 'Not committed', ...insert('/sdlc:plan') }) }
  if (isBuilt) return { steps, now: 'build', note: 'Merged', ...HELP }
  if (code === 'open') {
    if (isAhead && isListed) return { steps, now: 'build', note: 'Not pushed', ...ask('push', 'Push the branch.') }
    const committed = isBehind ? PULL : { note: 'Code committed', ...insert('/sdlc:build') }
    return { steps, now: 'build', ...(inReview() ?? committed) }
  }
  if (onBase.includes(at('plan'))) return { steps, now: 'build', note: 'No unmerged code', ...HELP }
  return start('build')
}
