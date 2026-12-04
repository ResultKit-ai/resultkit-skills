# Daily skill copy: set-up and restart runbook

For Claude, never read aloud: the person hears no file path and no technical term (BDD 2507 Scenario 1.2).

## The check
Every day at 9:00 AM on this computer, run Claude with the prompt below. It reads `get_skills_to_copy` and pipes the answer to `scripts/copy-skills.sh`, which writes only skills whose `saved_at` changed.

`claude -p "Use the ResultKit connector's get_skills_to_copy for my organization, save the answer to a temporary file and run <skill folder>/scripts/copy-skills.sh on it. Say nothing else."`

`<skill folder>` is where this skill is installed (the folder holding this `references/` folder). Use its absolute path.

## Schedule it so it survives a restart (Scenario 1.3)
A schedule that lives only in a running Claude session is gone after a restart. Use the computer's own scheduler:

| Computer | Schedule |
|---|---|
| Linux | `crontab -e`, add `0 9 * * * <the claude command>`. Cron persists across restarts; if the computer is off at 9:00 the run is skipped until tomorrow. |
| macOS | A LaunchAgent in `~/Library/LaunchAgents` with `StartCalendarInterval` Hour 9, Minute 0, then `launchctl load` it. It loads at login and, unlike cron, runs a missed 9:00 when the computer wakes. |
| Windows | `schtasks /create /tn ResultKitSkills /sc daily /st 09:00 /tr "<the claude command>"`. Tick "run as soon as possible after a missed start" for a task that missed 9:00. |

Add the entry once. Before adding, list the scheduler and skip if a ResultKit skills entry is already there, so asking again never makes a second one.

## Checking it survived
After a restart: `crontab -l` / `launchctl list | grep resultkit` / `schtasks /query /tn ResultKitSkills` shows the entry. The skills folder's `.resultkit-copied.json` lists each copied skill with its `saved_at`.

## What the copy does with a skill that goes away
A skill no longer in the answer (unshared, or deleted) has its copy removed, but only if this script copied it. Folders the person made are never touched. A skill whose files hold an unsafe path is skipped and its last good copy kept.
