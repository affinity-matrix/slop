# {{#umbrella}}Changelog{{/umbrella}}{{#single}}Workflow changelog{{/single}}

Index of every change made through this workflow{{#umbrella}}, to the projects under this folder{{/umbrella}} and to the workflow itself. Newest first, one line each.{{#single}} It is not the project's release notes.{{/single}}

This is an index, not the record. What a change did is in its spec (`specs/done/` once finished); why things are that way is in the decision records (`decisions/`); how things work now is in `{{PROJECT_FILE}}`. A change without a spec (fast, setup, a change to the workflow) has only this line, its commit and any decision record.

Format: `- YYYY-MM-DD · {{#umbrella}}[tag] · {{/umbrella}}spec, fast{{#umbrella}} or setup{{/umbrella}}{{#single}}, setup or meta{{/single}} · what changed, in a few words · decisions`.{{#umbrella}} Tags: `[meta]`, or a project's folder name.{{/umbrella}} A fast change has no spec to hold its review, so its line ends with the verdicts: `reviewed PASS, checked PASS`.

---

- {{DATE}} · {{#umbrella}}[meta] · {{/umbrella}}setup · The workflow: rules, project file{{#umbrella}}s{{/umbrella}}, specs, decision records and the agent team
