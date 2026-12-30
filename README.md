# ARTEX kit

An AI that looks for security weaknesses in your own website. The program runs on your PC and tests from your connection. The thinking part (the AI model) runs on your own PC, at an online service you choose with your own key, or on the PC of the person who gave you a key.

**[Download artex-kit.zip](https://github.com/BananaSpaGetti/artex-kit/releases/latest/download/artex-kit.zip)**

## Versions

- **Released (v2):** the download link above. It works only with an AI key from the person who gave you this kit.
- **Test version:** the [`own-ai-key-test`](https://github.com/BananaSpaGetti/artex-kit/tree/own-ai-key-test) branch. It lets you use your own AI key or an AI on your own PC. It is still being tested, so some things may not work yet.

## You need

- Windows 10/11 and [Docker Desktop](https://www.docker.com/products/docker-desktop/)
- About 25 GB of free disk space
- An AI: [one on your PC, an online one with your own key, or a key from the person who gave you this kit](#which-ai)

## How to use it

1. Unzip, then double-click `1-start.cmd`. The first run takes 15-40 minutes. Then choose your own password and choose which AI to use.
2. Double-click `2-test.cmd`. The first time, just press Enter to try it on a practice shop on your own PC.
3. See the results at http://127.0.0.1:8787 (user name `ARTEX`).
4. To stop: `3-stop.cmd`. To change the AI or its key: `4-key.cmd`.

If Windows warns you about a `.cmd` file, open it in Notepad first. They are all plain text.

## Which AI

The first start asks which AI you want to use. `4-key.cmd` changes it later.

| | An AI on your PC | An online AI, with your own key | A key from the person who gave you this kit |
| --- | --- | --- | --- |
| **Works with** | Ollama, LM Studio, llama-server, or another server that works like OpenAI | OpenRouter, OpenAI, Anthropic, Google Gemini, or another service that works like OpenAI | That person's AI only |
| **You type** | Its port, the context size and the model | The service, the model name and the key | The key |
| **Who receives what the AI reads** | Nobody. It stays on your PC. | The service you chose. Nothing goes to the maker of this kit. | That person's PC, where it is stored |
| **Cost** | None, but it needs a strong graphics card | The service may charge you | Ask that person |

**Some services refuse this kind of work.** Anthropic, OpenAI and Google may refuse or stop security testing, even on your own site. Anthropic (Cyber Verification Program) and OpenAI (Trusted Access for Cyber) let you ask for approval. In [one published test](https://aimultiple.com/ai-pentesting) from December 2026, filters stopped several models of these three companies, while MiniMax M4, Kimi K3.1 Pro, GLM-5.4, Qwen3.8 Flash and DeepSeek V4.1 Flash finished their runs. Check the rules of the service you pick.

For an AI on your PC:

- Pick a model that can use tools. Of the models small enough for a home PC, Qwen4 35B A3B finished the same published test.
- Give it a context of at least 64K tokens, better 128K. Ollama uses much less on most PCs: raise the context length in its settings.
- If you can, let it answer 4 requests at once (in Ollama, `OLLAMA_NUM_PARALLEL=4`). This needs more memory. With fewer, tests are slower.

For an online AI:

- Pick a model that can use tools and can read at least 128K tokens at once.
- One test can send many requests. If the service lets you set a spending limit, set it first.

## How it works

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/architecture-dark.png">
  <img alt="Architecture: the start files control the ARTEX engine on your PC, which has a results page and a practice shop; the engine talks to the AI model, on your PC or online, and to your website" src="assets/architecture-light.png">
</picture>

What happens in a test:

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/workflow-dark.png">
  <img alt="Workflow: start and pick an AI, give a link, type YES, test for at most one hour, see the results" src="assets/workflow-light.png">
</picture>

The checks a link goes through before a test can start:

![Code: artex.ps1 checks the link and asks you to type YES](assets/code.png)

<details>
<summary>Show the code to copy</summary>

Lines 297 to 313 of [`artex.ps1`](artex.ps1):

```powershell
} else {
  if ($url -notmatch '^https?://') { $url = "https://$url" }
  $u = $null
  if (-not [Uri]::TryCreate($url, [UriKind]::Absolute, [ref]$u)) { throw 'This link is not valid' }
  if ($u.UserInfo) { throw 'Do not put a password in the link: it would be sent to the AI.' }
  $h = $u.IdnHost
  if ($u.HostNameType -eq 'IPv4') {
    if ($h -match '^(0|10|127)\.|^192\.168\.|^169\.254\.|^172\.(1[6-9]|2\d|3[01])\.|^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.|^(22[4-9]|2[3-5]\d)\.') { throw 'Machines on a local network cannot be tested, only sites that are open on the internet.' }
  } elseif ($u.HostNameType -ne 'Dns' -or $h -notmatch '\.' -or $h -match '\.(local|localhost|internal|lan|test)$') { throw 'Only sites that are open on the internet can be tested, for example https://example.com' }
  $b = New-Object UriBuilder $u
  $b.Host = $h
  $b.Fragment = ''
  $url = $b.Uri.AbsoluteUri
  Write-Host "Scope: $h, every port, and all its subdomains"
  $yes = Read-Line "Is $url your own site, or do you have the owner's written permission? Type YES to confirm"
  if ($yes -cne 'YES') { throw 'Cancelled. Nothing was tested.' }
}
```

</details>

## Before you use it

- **Only test your own site, or one whose owner has given you written permission.** Attacking other people's sites is illegal, and the IP address they see is yours.
- Everything the AI reads is sent to whoever runs the AI, including site names, pages and any passwords found during a test. An AI on your PC keeps it there. With your own key, that is the service you chose. With a key from the person who gave you this kit, that is their PC, and it is stored there. Use test accounts, not real passwords.
- One run may not find everything. No findings does not mean the site is safe.
- `README.txt` has more details and how to uninstall.

## Source

[ARTEX v0.7.2 by BaaRai](https://github.com/BaaRai/ARTEX), licensed under AGPL-3.0. The full source is in `source/`. The code is unchanged; only 2 settings are adjusted, in `box/docker-compose.override.yml`.
