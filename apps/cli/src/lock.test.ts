import { afterEach, beforeEach, expect, test } from "bun:test"
import { existsSync } from "node:fs"
import { mkdtemp, readFile, rm, utimes, writeFile } from "node:fs/promises"
import { tmpdir } from "node:os"
import { join } from "node:path"

import { TOKEN_ENV, withLock } from "./lock"

let dir = ""
let path = ""
beforeEach(async () => {
  dir = await mkdtemp(join(tmpdir(), "wai-lock-"))
  path = join(dir, "dev.lock")
})
afterEach(async () => {
  await rm(dir, { force: true, recursive: true })
})

const fast = { pollMs: 10, waitMs: 2000 }

test("callers take turns: one sequence never interleaves with another", async () => {
  const log: string[] = []
  const waited: number[] = []
  const step = (name: string) => async () => {
    log.push(`${name} open`)
    await Bun.sleep(30)
    log.push(`${name} reload`)
    await Bun.sleep(30)
    log.push(`${name} shot`)
  }
  await Promise.all([
    withLock(path, step("a"), fast),
    Bun.sleep(5).then(() =>
      withLock(path, step("b"), { ...fast, onWait: (pid) => waited.push(pid) }),
    ),
  ])
  expect(log).toEqual([
    "a open",
    "a reload",
    "a shot",
    "b open",
    "b reload",
    "b shot",
  ])
  expect(waited).toEqual([process.pid])
  expect(existsSync(path)).toBe(false)
})

test("released when the work throws", async () => {
  await expect(
    withLock(path, () => Promise.reject(new Error("boom")), fast),
  ).rejects.toThrow("boom")
  expect(existsSync(path)).toBe(false)
})

test("gives up after the wait, naming the holder", async () => {
  const held = withLock(path, () => Bun.sleep(300), fast)
  await Bun.sleep(20)
  await expect(
    withLock(path, () => Promise.resolve("never"), { ...fast, waitMs: 50 }),
  ).rejects.toThrow(`pid ${process.pid}`)
  await held
})

test("a dead holder's lock is taken over", async () => {
  await writeFile(path, JSON.stringify({ pid: 999_999, token: "dead" }))
  expect(await withLock(path, () => Promise.resolve("mine"), fast)).toBe("mine")
})

test("a live holder that stopped touching the lock is stale", async () => {
  await writeFile(path, JSON.stringify({ pid: process.ppid, token: "hung" }))
  const old = new Date(Date.now() - 60_000)
  await utimes(path, old, old)
  expect(
    await withLock(path, () => Promise.resolve("mine"), {
      ...fast,
      staleMs: 30_000,
    }),
  ).toBe("mine")
})

test("the holder keeps it fresh while it works", async () => {
  await withLock(
    path,
    async () => {
      const old = new Date(Date.now() - 60_000)
      await utimes(path, old, old)
      await Bun.sleep(120)
      // A waiter with a short stale time still sees it as held.
      await expect(
        withLock(path, () => Promise.resolve("stolen"), {
          ...fast,
          staleMs: 300,
          waitMs: 50,
        }),
      ).rejects.toThrow("too long")
    },
    { ...fast, staleMs: 300 },
  )
})

test("commands inside `wai dev run` share its lock; strangers don't", async () => {
  await withLock(
    path,
    async (token) => {
      expect(await readFile(path, "utf-8")).toContain(token)
      // A child of `wai dev run` has the token in its env: no wait.
      process.env[TOKEN_ENV] = token
      expect(
        await withLock(path, () => Promise.resolve("inner"), {
          ...fast,
          waitMs: 0,
        }),
      ).toBe("inner")
      process.env[TOKEN_ENV] = "someone-else"
      await expect(
        withLock(path, () => Promise.resolve("x"), { ...fast, waitMs: 30 }),
      ).rejects.toThrow("too long")
      Reflect.deleteProperty(process.env, TOKEN_ENV)
    },
    fast,
  )
  expect(existsSync(path)).toBe(false)
})
