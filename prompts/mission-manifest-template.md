# Mission manifest template

A mission = the finite end-state the fleet is looped toward. "Loop until done"
needs a *done*: without a completion object, a drained lane idles forever at
widening cadence and only the operator ever stops a loop. The manifest is that
object — one JSON checklist per mission at
`<OPS>/missions/<MISSION>.manifest.json`.

**JSON, not Markdown, on purpose.** Checklists kept in prose get "helpfully"
reworded by fresh contexts — items softened, merged, or dropped mid-mission. A
probe-backed JSON file resists casual edits and gives the orchestrator something
to *evaluate*, not *interpret* (the manifest/oracle pattern from long-running-
agent harnesses: trust a machine-checked list over the model's memory of one).

Copy the block below:

```json
{
  "mission": "<MISSION_ID>",
  "description": "<one line: the end-state this fleet exists to reach>",
  "created": "<YYYY-MM-DD>",
  "items": [
    {
      "id": "<ITEM_ID>",
      "description": "<one acceptance criterion, precisely stated>",
      "probe": "<real command that proves it LIVE, e.g. curl -sf https://app.example.com/healthz>",
      "pass": false,
      "evidence": ""
    }
  ]
}
```

## Rules

1. **Every item carries a real probe.** A live, real-path command — hit the
   deployed endpoint, query the running system. "CI is green" / "the PR merged"
   is not a probe. If you can't write a probe for it, it isn't an acceptance
   item yet.
2. **Every item starts `"pass": false`.** File the manifest with the mission,
   before any work lands.
3. **Workers flip items, with evidence.** Set `"pass": true` only after running
   the probe live; paste the probe output into `"evidence"` AND into the closing
   signal's activity log. No output, no flip.
4. **The orchestrator evaluates every wake.** Spot-check probes on items
   claiming pass; flip back any item whose probe now fails (and say so).
5. **All items pass → mission complete.** The orchestrator posts a
   MISSION-COMPLETE digest to the operator, flips the mission's remaining
   signals to DONE/SUPERSEDED, and instructs workers to stand down — see
   RUNBOOK "Mission completion".
6. **Don't grow or reword the manifest casually.** New scope = a new signal plus
   an operator-approved item. Rewording items mid-mission is the exact failure
   this format exists to prevent.

— lodestar
