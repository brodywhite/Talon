import assert from "node:assert/strict"
import test from "node:test"
import { filterCompletedResults } from "../lib/completed-result-filters.ts"

test("completed results combine contact, text, and location filters before sorting", () => {
  const contacts = { email: "person@example.com", linkedin: "example.com/person" }
  const contributors = [
    { name: "Person A", username: "a", location: "NYC", contributions: 2, contacts },
    { name: "Person B", username: "b", location: "New York", contributions: 5, contacts },
    { name: "Person C", username: "c", location: "Boston", contributions: 8, contacts },
    { name: "Person D", username: "d", location: "NYC", contributions: 9, contacts: { ...contacts, linkedin: " " } },
  ]
  const result = filterCompletedResults(contributors, new Set(["email", "linkedin"]), "high-low", " PERSON ", "NYC")
  assert.deepEqual(result.sorted.map(({ username }) => username), ["b", "a"])
  assert.equal(result.filteredByToggles.length, 3)
  assert.deepEqual(contributors.map(({ username }) => username), ["a", "b", "c", "d"])
})
