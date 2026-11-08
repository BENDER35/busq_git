# Technical documentation — `ghrepos.py`

Detailed, function-by-function explanation of the `ghrepos.py` program: how it is structured, what each piece does, what GitHub endpoints it consumes and why it is designed this way. Code references use the format `archivo:línea`.

---

## 1. Overview

`ghrepos.py` is a **GitHub REST API v3 client** (specifically the *Search API* and *Repository API*) that does three things:

1. **Search** repositories (`search`) with GitHub Search qualifiers.
   After showing the table, if there is an interactive terminal it offers **download the code of all results** and after **all releases** of each one.
2. **Download** repositories (`download`) by name or URL, in four modes:
   source code (`tarball`, `zip`, `clone`) or binaries published in the
   releases (`release`). `--all-releases` downloads all releases of each repo.
3. **Inspect** a repository (`show`) showing its metadata.

It is designed to run in terminals and pipelines, so:
- **No dependencies** outside the Python standard library.
- Separates **data** (stdout) from **progress** (stderr) so it can be used with `jq`, `xargs` and pipelines.
- Reads the authentication token **only from environment variables**, never from files.
- Validates paths during file extraction to avoid *path traversal* attacks.

### High-level flow

```
 LÍNEA DE COMANDOS
        │  ./ghrepos.py search "scrapy" -l python --download 3
        ▼
 build_parser() ──► argparse (3 subcommands, shared arguments)
        │
        ▼
     main()  ──► args.func(args)   (cmd_search / cmd_download / cmd_show)
        │
        ├─── search  ──► build_query() ─► search_repos() ─► [table | JSON]
        │                                        │
        │                                        └─► (TTY) ask_yes_no("Code?")
        │                                              └─► download_many() ─► download_repo()
        │                                        └─► (TTY) ask_yes_no("Releases?")
        │                                              └─► download_all_releases_many()
        │                                                    └─► list_releases() ─► download_all_releases()
        ├─── download ─► resolve_repo() ─► download_repo()  ──► ┌─ clone ──► subprocess git clone
        │                                                        ├─ tarball/zip ─► archive_repo() ─► _extract()
        │                                                        └─ release ─► fetch_release() ─► download_release() ─► fetch_asset()
        └─── show ────► resolve_repo() ─► api_get("/repos/{full_name}") ─► [table | JSON]
                   ▲
                   └──────────────── api_get() ── HTTP client + error handling + rate limits
```

---

## 2. Code structure

| Range | Function / block | Responsibility |
|---|---|---|
| `:1–19` | header and imports | only stdlib; `tarfile`/`zipfile` for extraction, `fnmatch`/`re` for releases |
| `:21–22` | constants | `API`, `User-Agent` header |
| `:25–34` | `auth_headers` | builds HTTP headers and adds the token |
| `:37–64` | `api_get` | JSON GET client + HTTP/network error handling |
| `:67–74` | `search_repos` | calls `/search/repositories` endpoint |
| `:77–83` | `fmt_size` | formats size (KB → MB/GB) legibly |
| `:86–100` | `print_results` | prints the results table |
| `:103–109` | `prompt_enabled` | decides if interactive prompts are allowed (TTY, no JSON nor `--no-prompt`) |
| `:112–121` | `ask_yes_no` | asks via terminal with `s`/`n` answer |
| `:124–151` | `cmd_search` | searches, shows results and chains prompts/downloads |
| `:154–170` | `build_query` | converts CLI flags into search qualifiers |
| `:173–185` | `resolve_repo` | normalizes names/URLs to `owner/repo` |
| `:188–198` | `code_args` | copy of `args` that forces code (never `release`) |
| `:201–204` | `download_many` | downloads the results and summarizes |
| `:207–227` | `download_repo` | calculates destination, idempotency and dispatches by mode |
| `:230–242` | `clone_repo` | executes `git clone` via `subprocess` |
| `:245–266` | `archive_repo` | downloads tarball/zipball and extracts it |
| `:269–273` | `resolve_branch` | finds the default branch |
| `:276–280` | `_safe_target` | guarantees extraction doesn't leave the destination |
| `:283–285` | `_strip_root` | removes the `owner-hash/` root folder from each entry |
| `:288–309` | `_extract` | safe zip/tar extraction |
| `:312–323` | `_StripAuthRedirect` / `_ASSET_OPENER` | drops `Authorization` when changing host |
| `:326–340` | `fetch_release` | chooses the release (last or `--tag`) |
| `:343–355` | `list_releases` | pages and returns all published releases |
| `:358–360` | `safe_name` | converts tag into a safe folder name |
| `:363–376` | `download_release` | filters assets and downloads each one |
| `:379–417` | `download_all_releases` | downloads all releases of a repo, tolerating failures |
| `:420–428` | `download_all_releases_many` | repeats the above for all results |
| `:431–450` | `fetch_asset` | streams an asset to a temp file and renames it |
| `:453–458` | `cmd_download` | resolves each argument and downloads |
| `:461–475` | `create_github_repo` | creates a new repository on GitHub |
| `:476–488` | `upload_release_github` | uploads a release to GitHub (simplified version) |
| `:489–501` | `copy_to_gitlab` | indicates the intention to copy a repo to GitLab |
| `:481–488` | `cmd_show` | shows/debugs a repo's metadata |
| `:484–541` | `build_parser` | defines the CLI with `argparse` |
| `:544–559` | `main` | entry point; validates `--limit` and flag warnings |

---

## 3. Input and CLI (`build_parser`, `main`)

`build_parser` (`:484–541`) uses `argparse` with two reuse techniques:

1. **Subparsers** (`:489`): a root parser with no action of its own and three daughters
   (`search`, `download`, `show`) that are mutually exclusive. Each child
   registers its handler in `set_defaults(func=...)` (`:529`, `:534`, `:539`),
   allowing `main` to simply run `args.func(args)` (`:559`).
2. **Shared parsents with `parents=`**: there are two auxiliary parsers without own help
   `common` (`:491–503`) and `dl` (`:505–516`), inherited by several subcommands.
   Thus `--mode`, `--dest`, `--branch`, `--depth`, `--tag` and
   `--asset` are available both in `search` and `download` without duplicating their definition — if tomorrow a download flag changes, only one place needs to be touched — `search` adds the interactive flow flags (`:520–529`):

| Flag | Effect |
|---|---|
| `--download N` | download code of the first N results |
| `--download-all` | download code of **all** results |
| `--all-releases` | download **all** releases of each result |
| `--no-prompt` | disables interactive questions after search |

`main` (`:544–559`) performs the only global normalization: limits `--limit` to the
Search API legal range (1–100) with `max(1, min(limit, 100))` (`:548`), because
the server returns an error if more than 100 are requested per page. It also warns
of flags that don't apply to the chosen mode (`--tag` outside `--mode release`, `--asset`
outside `--mode release`/`--all-releases`, and `--branch` inside `release`,
`:549–558`).

---

## 4. HTTP client layer (`auth_headers`, `api_get`)

### Headers (`:25–34`)

`auth_headers` builds the request with:

- `User-Agent: ghrepos-script` — **mandatory** in the GitHub API; without it
  it rejects the request with 403.
- `Accept: application/vnd.github+json` — official media type of v3.
- `X-GitHub-Api-Version: 2022-11-28` — pin of the API version.
- `Authorization: Bearer <token>` — only if `GITHUB_TOKEN` or `GH_TOKEN`
  exists in the environment (`:31–33`). The token is *sensitive*: read on the fly,
  never ends up in any log, and the header only exists in memory during the call.

### Request and errors (`:37–64`)

`api_get(path, params, missing_ok)` is the generic GET client. Concatenates the
path with URL-encoded parameters (`:38–40`), executes the call with a 30 s timeout
(`:43`) and returns parsed JSON. All error handling converges here:

| Exception | Code | Action |
|---|---|---|
| `HTTPError`, 404 and `missing_ok=True` | `:46–47` | returns `None` (used by `fetch_release` for non-existent tags) |
| `HTTPError`, 403 and message with "rate limit" | `:53–57` | prints hint to export `GITHUB_TOKEN` |
| `HTTPError`, 401 | `:58–59` | warns about invalid/scope-less token |
| `HTTPError`, others | `:60–61` | shows code and API message |
| `URLError` | `:63–64` | no network / DNS / proxy: message with the reason |

Note that the error message is extracted from the **JSON body** of the response
(`:48–52`), not from the server's generic text, because GitHub returns useful
descriptions (`"API rate limit exceeded..."`) in the `message` field.

The `missing_ok` parameter exists so that a 404 is an expected result and not a fatal error: `fetch_release` uses it to distinguish "that tag has no release" from a real API failure.

---

## 5. Search (`build_query`, `search_repos`)

### From flags to qualifiers (`:154–170`)

GitHub Search understands *qualifiers* (`qualifiers`). `build_query` translates the
CLI flags into a search string:

| Script flag | Generated qualifier |
|---|---|
| `-l python` | `language:python` |
| `--min-stars 1000` | `stars:>=1000` |
| `--created 2024-01-01` | `created:>=2024-01-01` |
| `--pushed 2024-01-01` | `pushed:>=2024-01-01` |
| `--archived exclude` | `archived:false` (by default) |
| `--archived only` | `archived:true` |
| `--archived any` | *(doesn't add a qualifier; archived are omitted from the search)* |

Qualifiers are joined with spaces and the query ends up being something like
`web scraping language:python stars:>=1000`. If the user gives neither text nor
filters, `build_query` aborts with a clear message (`:168–169`) instead of
triggering an empty search.

### The endpoint (`:67–74`)

`search_repos` calls `GET /search/repositories` with `q`, `sort`, `order` and
`per_page` (capped at `--limit`). Two subtle details:

- **Pagination is fake**: requests `page=1` and truncates with `items[:limit]`
  (`:73–74`). For lists up to 100 results (the max `--limit`) one page is enough
  and avoids extra *rate limit* consumption.
- The Search API doesn't allow more than **100** results per page, hence
  `per_page = min(limit, 100)` (`:68`).

### Formatting and presentation

- `fmt_size` (`:77–83`): the API gives size in **kilobytes**; the function converts
  to B/KB/MB/GB iterating units, with a decimal for large sizes. Also used for
  the size of each asset in `download_release`.
- `print_results` (`:86–100`): prints a table with index, `full_name`, stars,
  size and last activity date. The way to align columns are the
  `f"{...:>3}"` / `f"{name:<45}"` format strings.

---

## 6. Output flow separation

The script carefully separates **stdout/stderr**, key for using it in pipelines:

- `stdout` = only data (search table, `--json` output, `show` summary).
- `stderr` = progress (`Downloading ...`, `Skipped ...`, asset list from
  `download_release`, `git clone` redirected with `stdout=sys.stderr` in `:240`,
  `N/M repos` summary in `:204`, releases summary in `:426`).

That's why this pipeline works without JSON contamination:

```bash
./ghrepos.py search "ia" -l rust --json | jq -r '.[].full_name'
```

---

## 7. Identifier resolution (`resolve_repo`)

`resolve_repo` (`:173–185`) normalizes any input to the canonical form `owner/repo`.
Accepts six formats:

| Input | Result |
|---|---|
| `octocat/Hello-World` | `octocat/Hello-World` |
| `https://github.com/octocat/Hello-World` | `octocat/Hello-World` |
| `https://github.com/octocat/Hello-World.git` | `octocat/Hello-World` |
| `https://github.com/octocat/Hello-World/tree/main` | `octocat/Hello-World` |
| `git@github.com:octocat/Hello-World.git` | `octocat/Hello-World` |
| `octocat/Hello-World/` | `octocat/Hello-World` |

Mechanism: if it starts with URL/SSH it cleans up (`urlparse` to get the path from the host in `:180`, or `split(":", 1)[1]` for the `git@` SCP format in `:178`) and discards `.git`. Then it takes the **first two segments** (`parts[0]` / `parts[1]`, `:185`), ignoring the rest of the path (branch, subdirectories...). If there aren't two segments, usage error (`:183–184`).

---

## 8. Download engine

### Destination and idempotency (`download_repo`, `:207–227`)

Each repo falls into `DEST/owner/repo` (`:209`), i.e. enigmatic structure type
`./repos/octocat/Hello-World`; in `--mode release` the tag is added as a subfolder
(`:211–213`), e.g. `./repos/jqlang/jq/jq-1.7.1/`. Before downloading it checks if
the destination directory **already exists and is not empty** (`:216`); in that case
it skips with a warning to `stderr`. This makes `download_repo` **idempotent**: it
is safe to re-run a batch without multiplying downloads. Since in release mode the
destination depends on the tag, the check is done **after** consulting the release,
so downloading two different tags of the same repo coexists without overwriting
and consuming an extra API call per already-downloaded repo.

Returns `bool` (downloaded or skipped) so that `download_many` (`:201–204`)
can summarize with `done/N repos`.

`download_repo` dispatches by mode (`:220–226`):

### `clone` mode → `clone_repo` (`:230–242`)

Directly delegates to `git`:

```python
git clone [--depth N] [--branch RAMA] https://github.com/owner/repo.git DEST
```

- `<git>` is detected with `shutil.which` (`:231`); if missing, the error itself
  suggests using `--mode tarball`.
- `--depth args.depth`: `1` by default (*shallow clone*, one commit); `0` is falsy,
  so **omits** the flag and clones the full history (`:236`).
- `subprocess.run` with `stdout=sys.stderr` (`:240`) to not dirty stdout.
- A `returncode` different from 0 (non-existent branch, network, permissions...)
  aborts with exit code 1 (`:241–242`).

### `tarball` / `zip` modes → `archive_repo` (`:245–266`)

Downloads the repo as a compressed file via the API:

- The endpoint name depends on the mode: `zipball` for zip, `tarball` for tar
  (`:246`).
- The **branch** is resolved with `resolve_branch` unless the user gives `--branch`
  (`:247`); the ref is URL-encoded with `safe=""` because it can contain `/`.
- The API endpoint responds with a **302 redirect to `codeload.github.com`**;
  `urllib` automatically follows the redirects and we end up with the file bytes
  in memory (`:252–253`).
- `dest.mkdir(parents=True)` (`:260`) creates the hierarchy, and the bytes are saved
  in a **temporary file** `DEST/.../nombre.download` (`:261`) before extracting.
- The `try/finally` (`:250–266`) guarantees the temp file is always deleted,
  even if extraction throws an exception; and if the download fails with 404,
  an indicative hint about the branch (`:255–258`) is added.

### `release` mode → `fetch_release` + `download_release` + `fetch_asset`

The only mode that doesn't download source code: downloads **already compiled files**
that developers upload as *assets* of a release.

- **Choose the release** (`fetch_release`, `:273–287`): without `--tag` it requests
  `GET /repos/{owner}/{repo}/releases?per_page=100` and traverses the list —ordered by date— taking the first that is not *draft* nor *prerelease*; if the repo only has prereleases, the first non-draft one is accepted. With `--tag` it uses the specific endpoint
  `GET /repos/{owner}/{repo}/releases/tags/{tag}` with `missing_ok=True`
  (`:275–279`), so a non-existent tag is a clear error and not a traceback. A repo
  without releases aborts with its own message (`:287`).
- **Folder name** (`safe_name`, `:290–292`): tags can contain `/` and other
  inconvenient characters; everything that is not `\w`, `.` or `-` is substituted
  by `_` and degenerate names (`.`, `..`) are discarded so the destination path
  cannot leave `DEST`.
- **Filter and download** (`download_release`, `:295–308`): `release["assets"]` is
  only the list of uploaded binaries (GitHub adds the zip/tar of source separately,
  it doesn't appear here). With `--asset` it filters with `fnmatch` (glob `*`, `?`,
  `[...]`) and if none match it aborts with a message indicating the pattern. Each
  asset is printed in `stderr` with its size (`fmt_size`) and downloaded to
  `DEST/owner/repo/TAG/`.
- **Download each asset** (`fetch_asset`, `:311–330`): without a token it uses
  `browser_download_url` (doesn't consume *rate limit* of the API); with
  `GITHUB_TOKEN` it uses the API URL with
  `Accept: application/octet-stream`, allowing download of private repos releases.
  The body is copied in **streaming** (`shutil.copyfileobj`, 256 KiB blocks) to a
  temp `.download` that is only renamed on finish, with the same
  `try/finally` pattern than `archive_repo`.
- **Safe redirects** (`_StripAuthRedirect`, `:259–270`): both the API and
  `github.com` respond with a 302 towards the download CDN
  (`release-assets.githubusercontent.com`). `urllib` forwards the original headers
  in the redirect, and the CDN rejects requests that carry
  `Authorization` together with its signed URL; the handler discards that header
  when the destination *host* changes, leaving the rest intact.

### `resolve_branch` (`:216–220`)

The default branch is never assumed: it queries `GET /repos/{owner}/{repo}` and
reads `default_branch`. There is only one shortcut: if the `GITHUB_REF` variable
exists in the environment (`:217–218`), it is used directly to allow other tooling
(CI, scripts) to fix the ref without an extra API call.

### `download_many` (`:148–151`) and `cmd_download` (`:333–338`)

- `search --download N` passes the first N results of `items` to
  `download_many` (`:110`).
- `download` with multiple arguments iterates `resolve_repo` + `download_repo`
  for each one (`:334–337`).

---

## 9. Safe extraction (`_extract`, `_strip_root`, `_safe_target`)

Extraction is the most delicate security point, and it has been done by hand
(instead of `extractall`) for two reasons: remove the root folder and control paths.

### Remove the root (`_strip_root`, `:230–232`)

GitHub compresses each repo inside a root folder of the form
`owner-hash-abc123/`. `_strip_root` divides each path into `("root", "rest")`
and returns only the rest, so files end up directly inside
`DEST/owner/repo` without an intermediate folder.

### Path traversal protection (`_safe_target`, `:223–227`)

Compressed files can contain paths like `../../etc/cron.d/x`. If extraction wrote
them literally, the content would leave the destination directory (**zip-slip attack**).
The defense is two-layered:

1. `resolved = (dest / relative).resolve()` — resolves any `..` that may exist.
2. It checks that `resolved.is_relative_to(dest.resolve())` (`:225–226`); if the
   final destination is not under the root, it aborts with `Unsafe path`.

Each file entry passes this check **before** being written.
In the case of tar, `member.name` is also rewritten with the root-less relative path
(`:254`), so that `tarfile` extracts exactly what was already validated.

> In Python 3.14 the default tar `data` filter also rejects unsafe paths; here the
> control is explicit and works in any Python 3.9+, maintaining additionally the
> desired root folder trimming.

### Compression supports

- **zip** (`:236–247`): iterates `namelist()`, recreates directories (entries ending
  in `/`) and writes the bytes of each file.
- **tar** (`:249–256`): `tarfile.open(..., "r:*")` auto-detects gzip/bz2/xz according
  to the file received from codeload.

---

## 10. Inspection (`cmd_show`, `:341–361`)

`show` queries `GET /repos/{owner}/{repo}` and extracts 18 fields. Two transformations:

- `license` arrives as object `{spdx_id: ...}`; reduced to its `spdx_id` (`:352–353`).
- `size` is humanized with `fmt_size` (`:354–355`).

Then it goes to the key/value table or JSON according to `--json`. It is also very
useful to **debug** a download that returned 404: it shows the real `default_branch`
that will then be used for download.

---

## 11. GitHub API rate limits

Request consumption varies by operation and by authentication:

| Operation | Code point | Without token | With token |
|---|---|---|---|
| Search | `:69` | 10/min | 30/min |
| Repo data (`.download`, `show`, `resolve_branch`) | `:219`, `:343` | 60/h | 5,000/h |
| Releases (`fetch_release`) | `:276`, `:280` | 60/h | 5,000/h |
| tarball/zipball download | `:195` | doesn't count (points to codeload) | same |
| Release asset download | `:314`, `:317` | doesn't count (points to `github.com`/CDN) | 1 call per asset (goes through the API) |

That's why the most efficient in terms of *rate limit* is `--mode tarball`/`zip`:
only one call (the `resolve_branch` one) and the heavy transfer comes from
`codeload.github.com`. `--mode clone` doesn't consume substantially the API, and
`--mode release` without token consumes **one single call** (the list or the tag of
releases), paying the rest with the downloads CDN; with token, each asset goes
through the API and subtracts from the budget. Since the release is resolved
before checking idempotency, an already-downloaded batch costs that call too.

If a limit is exceeded, `api_get` (`:53–57`) reports it and suggests exporting
the token, which multiplies search limits by 3 and data limits by ~83.

---

## 12. Error handling (summary)

| Scenario | Where detected | Output |
|---|---|---|
| `--limit` out of range | `main` `:422` | clipped to [1,100] |
| `--tag`/`--asset` outside `--mode release` | `main` `:427–430` | warning to `stderr` and ignored |
| `--branch` inside `--mode release` | `main` `:423–426` | warning to `stderr`: use `--tag` |
| No search criteria | `build_query` `:129` | clear message + exit 1 |
| Invalid repo name | `resolve_repo` `:143` | clear message + exit 1 |
| Rate limit 403 | `api_get` `:53` | token hint + exit 1 |
| Bad token 401 | `api_get` `:58` | warning + exit 1 |
| No network | `api_get` `:63` | reason + exit 1 |
| Non-existent branch (404) | `archive_repo` `:203` | branch hint + exit 1 |
| Repo without releases or non-existent tag | `fetch_release` `:278`, `:287` | clear message + exit 1 |
| Release without assets (or without `--asset` match) | `download_release` `:302` | message with the pattern + exit 1 |
| Asset download failure (404/403) | `fetch_asset` `:325–328` | code and reason + exit 1 |
| `git clone` failure | `clone_repo` `:188` | return code + exit 1 |
| Malicious file | `_safe_target` `:226` | aborts extraction + exit 1 |

In all cases the program ends with _exit code_ `1` (not 0), allowing scripts to detect failures.

---

## 13. Possible extensions

- **Real pagination** in `search` for volumes >100 (loop over `page=2..N`).
- **Batch download from a list** read from a file or stdin.
- **Retries with backoff** (the Search API sometimes responds `503` temporary) and
  respecting the `Retry-After` header.
- **Parallelization** with `concurrent.futures` for several repos at once, controlling
  the *rate limit*.
- **Output in other table formats** (SSV/CSV) besides text/JSON.
- **Download all releases** of a repo (today only the last or the `--tag`) and the
  *assets* of the API's ancillary downloads.
- **Create a GitHub repository** and **upload release** after the mass download.
- **Copy repository to GitLab** and manage releases on both platforms.
- Identify **private** repos and ask for the token explicitly before calling.