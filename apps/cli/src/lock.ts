// An exclusive lock across processes, for `wai dev`: several agents share one game client, and one
// agent's open → reload → shot must not interleave with another's. The lock file is created with
// O_EXCL and holds { pid, token }; its holder touches it every few seconds, so a lock whose holder
// died (pid gone) or stopped touching it (mtime too old) is stale and taken over.
import { readFileSync, unlinkSync } from "node:fs"
import { link, open, readFile, rename, unlink, utimes } from "node:fs/promises"

export interface LockOptions {
  waitMs: number // give up after this long
  staleMs?: number // a lock untouched this long is abandoned
  pollMs?: number
  onWait?: (holder: number) => void // once, when someone else holds it
}

interface Holder {
  pid: number
  token: string
}

// `wai dev run` hands its token to the command it starts, whose wai dev commands then share the lock.
export const TOKEN_ENV = "WAI_DEV_LOCK"
const TOUCH_MS = 5000

const alive = (pid: number) => {
  try {
    process.kill(pid, 0)
    return true
  } catch (error) {
    // EPERM: it exists but isn't ours.
    return (error as NodeJS.ErrnoException).code === "EPERM"
  }
}

async function holder(
  path: string,
): Promise<(Holder & { mtime: number }) | undefined> {
  const file = await open(path, "r").catch(() => {})
  if (!file) {
    return
  }
  try {
    const { mtimeMs } = await file.stat()
    const parsed = JSON.parse(await file.readFile("utf-8")) as Partial<Holder>
    return {
      mtime: mtimeMs,
      pid: Number(parsed.pid),
      token: String(parsed.token),
    }
  } catch {
    // Half-written by a holder that's creating it right now: treat it as held.
    return { mtime: Date.now(), pid: process.pid, token: "" }
  } finally {
    await file.close()
  }
}

// Moves a stale lock aside, then checks it was the one judged stale: if another waiter replaced
// it in between, it goes back (link fails if a newer one is already there, which is fine too).
async function breakStale(path: string, seen: Holder) {
  const aside = `${path}.${process.pid}.stale`
  if (
    !(await rename(path, aside).then(
      () => true,
      () => false,
    ))
  ) {
    return
  }
  const moved = await readFile(aside, "utf-8").catch(() => "")
  if (!moved.includes(`"token":"${seen.token}"`)) {
    await link(aside, path).catch(() => null)
  }
  await unlink(aside).catch(() => null)
}

// Runs `fn` holding the lock at `path`. Inside `wai dev run`, the inherited token means the lock
// is already ours.
export async function withLock<T>(
  path: string,
  fn: (token: string) => Promise<T>,
  opts: LockOptions,
): Promise<T> {
  const inherited = process.env[TOKEN_ENV]
  const current = await holder(path)
  if (inherited && current?.token === inherited) {
    return fn(inherited)
  }
  const staleMs = opts.staleMs ?? 30_000
  const token = crypto.randomUUID()
  const deadline = Date.now() + opts.waitMs
  let told = false
  for (;;) {
    const file = await open(path, "wx").catch(
      (error: NodeJS.ErrnoException) => {
        if (error.code !== "EEXIST") {
          throw error
        }
      },
    )
    if (file) {
      await file.writeFile(JSON.stringify({ pid: process.pid, token }))
      await file.close()
      break
    }
    const other = await holder(path)
    if (other && (!alive(other.pid) || Date.now() - other.mtime > staleMs)) {
      await breakStale(path, other)
      continue
    }
    if (Date.now() > deadline) {
      throw new Error(
        `Another agent's wai dev command has held ${path} for too long (pid ${other?.pid}). Try again later.`,
      )
    }
    if (!told && other) {
      opts.onWait?.(other.pid)
      told = true
    }
    await Bun.sleep(opts.pollMs ?? 250)
  }
  const touch = setInterval(
    () => {
      const now = new Date()
      utimes(path, now, now).catch(() => null)
    },
    Math.min(TOUCH_MS, staleMs / 3),
  )
  // Ctrl-C or a kill shouldn't leave the lock behind for the stale timeout.
  const release = () => {
    try {
      if (readFileSync(path, "utf-8").includes(`"token":"${token}"`)) {
        unlinkSync(path)
      }
    } catch {
      // Already gone.
    }
  }
  const quit = () => process.exit(130)
  process.once("exit", release)
  process.once("SIGINT", quit)
  process.once("SIGTERM", quit)
  try {
    return await fn(token)
  } finally {
    clearInterval(touch)
    process.removeListener("exit", release)
    process.removeListener("SIGINT", quit)
    process.removeListener("SIGTERM", quit)
    release()
  }
}
