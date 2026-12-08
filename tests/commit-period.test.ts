import assert from "node:assert/strict"
import test from "node:test"
import { commitWindow, isCommitPeriod } from "../lib/commit-period.ts"

test("commit periods accept only the supported values", () => {
  for (const value of ["all", "1", "3", "6", "12", "24"]) assert.ok(isCommitPeriod(value))
  for (const value of ["2", "toString", 3, null]) assert.equal(isCommitPeriod(value), false)
})

test("rolling windows clamp month ends and preserve the UTC time", () => {
  assert.deepEqual(commitWindow("1", new Date("2024-03-31T12:34:56Z")), {
    since: "2024-02-29T12:34:56.000Z",
    until: "2024-03-31T12:34:56.000Z",
  })
  assert.equal(commitWindow("24", new Date("2024-02-29T00:00:00Z")).since, "2022-02-28T00:00:00.000Z")
})
