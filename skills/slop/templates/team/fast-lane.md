# Fast lane

A small change the user asks for can skip the spec and the documenter. It never skips the builder, the reviewer or the checker. It exists because a typo fix that costs a spec invites skipping the workflow altogether; it is judged on the finished diff because every change sounds small to whoever wants it.

The coordinator reads this before starting a fast change; the builder and the reviewer of one read it as part of their brief.

## What qualifies

All of it: the user asked for this change in so many words; {{#umbrella}}it is in one project; {{/umbrella}}it stays within the limits below, new files counted in full; it touches none of the `never_fast` paths in `{{PROJECT_FILE}}`{{#single}}, nor `AGENTS.md` or anything under `workflow/` except its changelog line{{/single}}; it loosens nothing; it settles nothing that needs a decision record; and it leaves `{{PROJECT_FILE}}` true as written. Where that file lists no `never_fast` paths, there is no fast lane.

## Limits

The most a fast change may come to: changed lines, added and removed together, and files. `{{CHECK}} --fast` reads them from this block.

```json
{
  "max_lines": {{FAST_LINES}},
  "max_files": {{FAST_FILES}}
}
```

## How it runs

The coordinator cuts a worktree (`{{FAST_WT_ADD}}`) and gives a builder the user's request as its brief. Then `{{CHECK}} --fast {{FAST_WT}}` measures the finished diff, and the reviewer and checker run as usual. The coordinator adds the changelog line, with `fast` where the spec number goes and the two verdicts at its end, and commits on the branch. Merging waits for the user, as with a spec.

## When it ends

- **The script decides, after the build.**{{#single}} It reads the limits and the paths from the main checkout, so a change can't loosen them for itself.{{/single}} A script ERROR, a reviewer's `NOT FAST`, or a builder who finds the change bigger than it looked each ends the lane: the coordinator writes a spec for the work, and the worktree carries over. There is no override.
- **No way round.** When a change doesn't qualify, before a build or after one, tell the user it takes a spec, however small it is, and offer to write it. Don't offer to raise the limits or to take a path off a `never_fast` list so that the change can go through. Those loosen the workflow: each is a change to how work is done, with a decision record, and only when the user asks for it.
- **No splitting.** One request is one change. Work that would take several fast changes in a row is a spec; the script warns when more than three land in a day{{#umbrella}} for one project{{/umbrella}}.
