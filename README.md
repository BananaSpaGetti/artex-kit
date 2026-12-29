# ARTEX kit

An AI that looks for security weaknesses in your own website. The program runs on your PC and tests from your connection. The thinking part (the AI model) runs on the key owner's PC.

**[Download artex-kit.zip](https://github.com/BananaSpaGetti/artex-kit/releases/latest/download/artex-kit.zip)**

## You need

- Windows 10/11 and [Docker Desktop](https://www.docker.com/products/docker-desktop/)
- About 25 GB of free disk space
- An AI key from the person who gave you this kit (it does not work without one)

## How to use it

1. Unzip, then double-click `1-start.cmd`. The first run takes 15-40 minutes. Then choose your own password and paste the key.
2. Double-click `2-test.cmd`. The first time, just press Enter to try it on a practice shop on your own PC.
3. See the results at http://127.0.0.1:8787 (user name `ARTEX`).
4. To stop: `3-stop.cmd`. To change the key: `4-key.cmd`.

If Windows warns you about a `.cmd` file, open it in Notepad first. They are all plain text.

## How it works

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/architecture-dark.png">
  <img alt="Architecture: the start files control the ARTEX engine on your PC, which has a results page and a practice shop; the AI model and your website are on the internet" src="assets/architecture-light.png">
</picture>

What happens in a test:

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/workflow-dark.png">
  <img alt="Workflow: start, give a link, type YES, test for at most one hour, see the results" src="assets/workflow-light.png">
</picture>

The checks a link goes through before a test can start:

![Code: artex.ps1 checks the link and asks you to type YES](assets/code.png)

## Before you use it

- **Only test your own site, or one whose owner has given you written permission.** Attacking other people's sites is illegal, and the IP address they see is yours.
- Everything the AI reads is sent to the key owner's PC and stored there, including site names, pages and any passwords found during a test. Use test accounts, not real passwords.
- One run may not find everything. No findings does not mean the site is safe.
- `README.txt` has more details and how to uninstall.

## Source

[ARTEX v0.7.2 by BaaRai](https://github.com/BaaRai/ARTEX), licensed under AGPL-3.0. The full source is in `source/`. The code is unchanged; only 2 settings are adjusted, in `box/docker-compose.override.yml`.
