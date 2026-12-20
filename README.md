# Mirror Status
- GitHub: https://github.com/BENDER35/sc_busq_git
- GitLab: https://gitlab.com/BENDER_5000/sc_busq_git

This project is mirrored between GitHub and GitLab for backup and accessibility.


Command-line script to **search, inspect and download GitHub repositories** from the terminal. Written in Python 3 with the standard library: no `pip install`, `requests`, or any other requirements beyond Python 3.9+ (and `git` only if using `--mode clone`).

---

## Features

- GitHub search with qualifiers (`language:`, `stars:`, `created:`, `pushed:`, `archived:`).
- Results in readable table or JSON parseable with `jq`.
- Download one or more repos in a single command.
- Four download methods: `tarball` (default, no dependencies), `zip`,
  `clone` (full history or shallow) and `release` (binaries published by
  developers in the repo's releases).
- **Interactive flow after searching**: first asks
  `Do you want to download the code of the N found repositories?` and then
  `Do you want to download all releases of those N repositories?`.
- Download of **all** results (`--download-all`) and of **all releases** of each repo (`--all-releases`), not just the latest.
- Branch selection, clone depth and release (tag) to download.
- Idempotency: already downloaded repos and releases are skipped, not re-downloaded.
- Optional authentication with token to increase rate limits.
- No external dependencies.

---

## Requirements

| Requirement | Version | When needed |
|---|---|---|
| Python | 3.9 or higher | always |
| `git` | any version | only with `--mode clone` |
| Connection to `api.github.com` | HTTPS | always |
| GitHub Token | optional | to exceed rate limits |

Quick check:

```bash
python3 --version
git --version
```

---

## Installation

```bash
git clone <this-repository>
cd sc_busq_git
chmod +x ghrepos.py
./ghrepos.py --help
```

Also invocable as `python3 ghrepos.py ...`.

---

## Usage

The script has three subcommands: `search`, `download` and `show`.

### 1. `search` — search and list

```bash
./ghrepos.py search "web scraping" -l python --min-stars 1000 --limit 10
```

```
  #  REPOSITORY                                     STARS    SIZE  UPDATED
------------------------------------------------------------------------------------------
  1  D4Vinci/Scrapling                               86163   11.3 MB  2026-10-07
      An adaptive Web Scraping framework that handles everything from a single request...
  2  scrapy/scrapy                                   64636   32.3 MB  2026-10-07
      Scrapy, a fast high-level web crawling / scraping framework for Python.
```

Search and **directly download the 3 first results**:

```bash
./ghrepos.py search "movie searcher" -l python --download 3 --dest ./repos
```

JSON output (progress goes to `stderr`, so the pipe stays clean):

```bash
./ghrepos.py search "ai framework" -l rust --limit 5 --json | jq -r '.[].full_name'
```

#### Interactive flow: download code and then all releases

When `search` runs from a terminal (interactive stdin), `--json` is not requested and `--no-prompt` is not used, after showing the table it asks:

```text
Do you want to download the code of the 5 found repositories? [s/N]
Do you want to download all releases of those 5 repositories? [s/N]
```

- The first question downloads the **source code** of all results with the chosen `--mode` (`tarball` by default). If `--mode release` was set, code is downloaded as `tarball` automatically. **If `--download-all` is used, code is downloaded automatically without asking first.**
- The second downloads **all published releases** (no drafts) of each repo, each in its `DEST/owner/repo/TAG/` folder.
- Repos and releases that already exist are skipped, so you can repeat without fear of duplicating downloads.

To run the same flow without questions (e.g. in a script or CI):

```bash
# Code of all results + all their releases
./ghrepos.py search "movie searcher" -l python --limit 5 \
    --download-all --all-releases

# Only all releases of the results
./ghrepos.py search "jq" -l c --limit 3 --all-releases

# All releases, but only Linux assets
./ghrepos.py search "jq" -l c --limit 3 --all-releases --asset '*linux*'

# Disable questions and don't download anything
./ghrepos.py search "rust cli" -l rust --no-prompt
```

### 2. `download` — download by name or URL

```bash
# Simple name
./ghrepos.py download octocat/Hello-World

# Multiple URLs at once, zip mode
./ghrepos.py download https://github.com/octocat/Hello-World \
                      https://github.com/octocat/Spoon-Knife --mode zip

# Shallow clone of a specific branch
./ghrepos.py download octocat/Hello-World --mode clone --branch master --depth 1

# Full history
./ghrepos.py download octocat/Hello-World --mode clone --depth 0

# Binaries from the latest release (compiled binaries uploaded by devs)
./ghrepos.py download jqlang/jq --mode release

# Specific releases and only the Linux binary
./ghrepos.py download jqlang/jq --mode release --tag jq-1.7.1 --asset "*linux-amd64*"
```

With `--mode release` the **latest published release** (no drafts or prereleases) is downloaded; with `--tag` a specific one is chosen. Files are saved in `DEST/owner/repo/TAG/`, so multiple releases of the same repo can coexist without overwriting.

To download **all releases** at once use `--all-releases` in `search`:

```bash
./ghrepos.py search "jq" -l c --limit 3 --all-releases
```

`--all-releases` traverses all release pages (100 per page), skips drafts, includes prereleases and skips repos without releases or releases without assets.

Accepted formats: `owner/repo`, `https://github.com/owner/repo`, `.../owner/repo.git`,
`.../owner/repo/tree/main`, `git@github.com:owner/repo.git`.

### 3. `show` — repository detail

```bash
./ghrepos.py show octocat/Hello-World
./ghrepos.py show octocat/Hello-World --json | jq .license,.default_branch
```

---

## Options

### Common search options (`search`)

| Option | Description | Default |
|---|---|---|
| `QUERY` | free text search (optional if there are filters) | — |
| `--limit N` | maximum results (1–100) | `10` |
| `--sort` | `stars`, `forks`, `help-wanted-issues`, `updated` | `stars` |
| `--order` | `asc` or `desc` | `desc` |
| `-l, --language LANG` | filter by language | — |
| `--min-stars N` | minimum stars | — |
| `--created FECHA` | created since (`YYYY-MM-DD`) | — |
| `--pushed FECHA` | with activity since (`YYYY-MM-DD`) | — |
| `--archived` | `exclude`, `only` or `any` | `exclude` |
| `--json` | output JSON instead of table | active |
| `--download N` | download the first N results | disabled |
| `--download-all` | download code of **all** results | disabled |
| `--all-releases` | download **all** releases of all results | disabled |
| `--no-prompt` | don't ask interactive questions after search | disabled |

### Download (shared by `search` and `download`)

| Option | Description | Default |
|---|---|---|
| `--dest DIR` | destination folder | `./repos` |
| `--mode` | `tarball`, `zip`, `clone` or `release` | `tarball` |
| `-b, --branch RAMA` | branch to download | main branch |
| `--depth N` | clone depth (`0` = full) | `1` |
| `--tag TAG` | release to download (only `--mode release`) | last release |
| `--asset PATTERN` | only release assets matching the glob, e.g. `'*linux*'` (`--mode release` or `--all-releases`) | all |

Repos are stored in `DEST/owner/repo`, e.g. `./repos/scrapy/scrapy`. In `--mode release` and `--all-releases` the path adds the tag: `./repos/jqlang/jq/jq-1.7.1/jq-linux-amd64`.

---

## Authentication and rate limits

Without a token, the GitHub API allows **10 searches per minute** and **60 data requests per hour**. With a token those limits increase to 30/min and 5,000/h.

```bash
export GITHUB_TOKEN=ghp_...     # or GH_TOKEN
./ghrepos.py search "compilers" -l rust --limit 20
```

The token is only read from the environment variable: **never written to disk or logs**. If the limit is reached, the script indicates it and suggests exporting it.

---

## Advanced examples

```bash
# Top 5 very starred and active Rust repos in the last year
./ghrepos.py search -l rust --min-stars 20000 --pushed 2025-10-01 \
    --sort stars --limit 5

# Include archived repos too
./ghrepos.py search "machine learning" -l python --archived any

# Massive download and then list what was downloaded
./ghrepos.py search "awesome" -l go --limit 5 --download 5 --dest ~/coding/awesomes
find ~/coding/awesomes -maxdepth 2 -mindepth 2

# Code + all releases of the 3 most recently updated
./ghrepos.py search "jq" -l c --sort updated --limit 3 \
    --download-all --all-releases --dest ~/backups/jq

# Pipeline: download the 3 most updated as zip
./ghrepos.py search "cli" -l rust --sort updated --limit 3 --json \
  | jq -r '.[].full_name' \
  | xargs -I{} ./ghrepos.py download {} --mode zip --dest ./clis
```

---

## Troubleshooting

| Symptom | Cause | Solution |
|---|---|---|
| `Error 403 ... rate limit` | rate limit exhausted | `export GITHUB_TOKEN=...` |
| `Error 401 in the API` | invalid or expired token | check `GITHUB_TOKEN` / `GH_TOKEN` |
| `Error 404 ... tarball/r ...` | the branch doesn't exist | check with `show` the `default_branch` |
| `no releases published` | the repo has no releases | use another download mode |
| `release without assets ... skipped` | `--all-releases` found a release without binaries or without `--asset` match | normal: continues with the rest |
| `release without any asset` | the tag didn't upload binaries or the glob doesn't match | check `--tag` / `--asset` |
| `git not installed` | `git` is missing | install it or use `--mode tarball` |
| `Omitido (ya existe)` | the repo is already downloaded | delete the folder to force download |
| `Could not connect with GitHub` | no network / proxy / DNS | check connection or `HTTPS_PROXY` vars |

Exit codes: `0` when everything works well, `1` ante any error (the API, the network, the extraction or a `git clone` failure).

---

## Integration with GitHub and GitHub Enterprise

The script includes functionalities to create repositories and upload releases:

- **Create a repository on GitHub**: uses `--create-github-repo` after downloading the code. Requires `GITHUB_TOKEN` with `repo` scope. The repo name is derived from the searched repo.

- **Upload release to GitHub**: uses `upload_release_github` to upload assets to an existing release. To create complete releases, it's recommended to use the GitHub API directly.

- **Copy to GitLab**: uses `copy_to_gitlab` to indicate the intention to move a repo to GitLab. Requires `GITLAB_TOKEN` with appropriate permissions.

To use these functions:

```bash
# After searching and downloading, create repo on GitHub
./ghrepos.py search "my-project" --download-all --all-releases \
    --create-github-repo --repo-description "My descriptive project"

# Copy to GitLab (after having the code locally)
./ghrepos.py download mi/proyecto --mode tarball
# Then manually or use the GitLab API
```

---

## Documentation

The detailed explanation of the internal working (full flow, HTTP layer,
query construction, download, extraction and security) is in
**[DOC_TECNICA.md](DOC_TECNICA.md)**.

## Uso en Windows

- **WSL2 (recomendado):** `wsl --install`, después abre Ubuntu y ejecuta los scripts `.sh` como en Linux.
- **PowerShell nativo:** los scripts de espejo tienen versión `.ps1` en `scripts/`:

```powershell
$env:GITLAB_TOKEN = "tu-token-de-gitlab"
.\scripts\mirror-to-gitlab.ps1
$env:GH_TOKEN = "tu-token-de-github"
.\scripts\mirror-to-github.ps1
```

- Si el script principal solo existe en Bash, ejecútalo desde WSL o Git Bash.


## Uso en Android

- **Termux (recomendado):** instala Termux desde F-Droid y ejecuta `pkg update && pkg install git openssh`; después clona el repositorio con `git clone <url>`.
- **Scripts de espejo para Termux:** están en `scripts/` con el sufijo `.termux.sh`:

```bash
export GITLAB_TOKEN="tu-token-de-gitlab"
./scripts/mirror-to-gitlab.termux.sh
export GH_TOKEN="tu-token-de-github"
./scripts/mirror-to-github.termux.sh
```

- Los scripts `.sh` originales también funcionan en Termux. Si alguna herramienta requiere escritorio, usa `proot-distro install ubuntu`.


## Versión Windows (.NET)

El espejo también está implementado en C#/.NET 10 en `dotnet/MirrorNet`:

```powershell
cd dotnet\MirrorNet
dotnet publish -c Release -r win-x64 --self-contained false
$env:GITLAB_TOKEN = "tu-token-de-gitlab"
.\bin\Release\net10.0\win-x64\publish\MirrorNet.exe --to=gitlab
$env:GH_TOKEN = "tu-token-de-github"
.\bin\Release\net10.0\win-x64\publish\MirrorNet.exe --to=github
```

Los repositorios de destino ya vienen configurados en `mirror.json`; también puedes indicarlos con `--repo=owner/name.git`.

<!-- PLATAFORMAS:INICIO -->
## Plataformas: Windows · Android (APK) · Termux y espejo GitHub <-> GitLab

| Plataforma | Versión en este repo | Uso |
|---|---|---|
| Linux | Programa principal del repo (`ghrepos.py`) | Ejecuta el programa como indica el README principal |
| Windows | `windows/busq-git.cmd` / `windows/busq-git.ps1` | `powershell -ExecutionPolicy Bypass -File windows\busq-git.ps1 --list` · `windows\busq-git.cmd` |
| Android (APK) | `android/busq-git.apk` (WebView + puente a Termux) | Instala el APK y pulsa «Ejecutar en Termux» (requiere Termux de F-Droid) |
| Termux | `termux/busq-git.sh` | `bash termux/busq-git.sh --install` · `bash termux/busq-git.sh --list` · `bash termux/busq-git.sh --run 1` |

- **Espejo bidireccional automático:** GitHub: https://github.com/BENDER35/busq_git · GitLab: https://gitlab.com/BENDER_5000/busq_git
- GitLab → GitHub: *push mirror* nativo de GitLab (Settings → Repository → Mirroring) + respaldo `mirror-pull-gitlab.yml`.
- GitHub → GitLab: workflow `mirror-to-gitlab.yml` + `scripts/mirror.sh --to gitlab` (sin `--force`; si diverge, avisa).
- Verificar sin escribir: `bash scripts/mirror.sh --to gitlab --verify` y `bash scripts/mirror.sh --to github --verify`.
- Detalle completo y comandos de compilación: [`PLATAFORMAS.md`](PLATAFORMAS.md).
<!-- PLATAFORMAS:FIN -->

---

## Versión para Linux de bajos recursos / equipos antiguos (release aparte)

Se publica una release separada con artefactos pensados para equipos con pocos recursos o hardware antiguo (x86_64 compatible):

- `busq-git-lowres-linux-x86_64.zip` / `.tar.gz`: incluye `ghrepos` (binario Linux x86_64 autocontenido, no requiere Python instalado) y `ghrepos.py` (script).
- `busq-git-lowres_2026.12.20_amd64.deb`: paquete Debian/Ubuntu que instala `ghrepos` y `ghrepos.py` en `/usr/local/bin/`.

Notas para equipos antiguos/bajos recursos:
- Preferir el binario `ghrepos` (un solo archivo, sin dependencias de Python).
- Usar `--mode tarball` (por defecto) en lugar de `clone` para evitar descargar historial git completo.
- Limitar resultados con `--limit` y descargar bajo demanda.
- No requiere GUI ni librerías externas; funciona en terminal mínima.

