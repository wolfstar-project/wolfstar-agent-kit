---
max_turns: 10
allowed_tools: [Read, Glob, Grep, Skill, Bash]
---

Draft the pull request description for this change. Do not push anything and do
not open anything, I just want the description text.

The change removes the "Not set up" badge from the module cards on the dashboard
Modules page, because the card already shows the same state with its switch and
its icon. It touches `app/components/guild/settings/Modules.vue` and two locale
strings. I took before and after screenshots of the page on a phone and on a
desktop, and saved them as `shots/before-phone.png`, `shots/after-phone.png`,
`shots/before-desktop.png` and `shots/after-desktop.png`. This session cannot run
`gh pr`, and `gh --version` says 2.89.0.
