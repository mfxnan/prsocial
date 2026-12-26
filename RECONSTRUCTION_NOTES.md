# Reconstruction notes

Pure-Python reconstruction from static analysis only (decompiled pseudocode, recovered strings, PyMethodDef map, docstrings). The original target was not executed and the reconstructed code was not run against any endpoint; syntax-checked with python3 -m py_compile only. Uncertain spots are marked in code with RECONSTRUCTION-UNCERTAIN comments (21 in each module).

## pr_social_follow.py

# pr_social_follow.py reconstruction notes

Static evidence only (decoded 825-string table, PyMethodDef map, Ghidra
pseudocode annotated with strings, module-exec pseudocode for constants /
dataclass fields). Original not executed; reconstructed code only
`py_compile`-checked, never run against any endpoint.

## High confidence
- Module constants: `PR_BASE`, `UA_WEB`, `IG_WWW`, `IG_APP_ID_DEFAULT`,
  `ASBD_DEFAULT`, `FALLBACK_MODELS` (5, in order), `UA_FALLBACKS` (5, in
  order), `DEFAULT_DOC_ID_FOLLOW=26508036048874888`,
  `DEFAULT_DOC_ID_LIKE=""`, `DEFAULT_DOC_ID_COMMENT=""`, `DOC_ID_CACHE={}`,
  `BUNDLE_CACHE=[]` — read directly from module-exec `PyDict_SetItem` calls.
- Dataclass fields/order/types for `IGAccount` and `Config` (annotations in
  module exec). `accounts` uses `field(default_factory=list)`,
  `cookies`/`web_cookies` use `field(default_factory=dict)`.
- Endpoints: PR `/api/cabinet/tasks/list` (params platform/p/net/sort=reward),
  `/api/cabinet/wallet/list`, `/api/tasks/<tid>/start|api-check|cancel`;
  IG `/api/graphql`, `/api/v1/web/likes/<id>/like/`,
  `/api/v1/web/comments/<id>/add/`, profile/media HTML fetches.
- Header sets for `_mobile_html_headers` / `_mobile_api_headers` / REST /
  PR API (names + literal values from string order).
- `_extract_page_tokens` regexes and token keys; `_build_gql_payload` keys.
- `normalize_proxy`/`mask_proxy`/`apply_proxy` validation messages and schemes.
- `is_feedback_text` keyword set; `strip_for_prefix`; `_rx`;
  `decode_jwt_payload`; `resolve_doc_id` bundle regex + cache + fallback log
  format; `_fetch_js_bundles` flow.
- CLI flags, defaults for `--cookie cookies.json` / `--ig-dir ig_cookies`,
  help strings, banner, `--follow`/`--probe` branches, thread+queue+Event
  wiring in `main`.
- `run_executor` overall order and log strings: proxy line, verify each
  account, fetch, dry-run line, task_start failure kinds
  (places→skip, 8 skips→refetch, already/limit/restricted/auth→stop),
  FeedbackRequired→cancel, poll task_check with eligible/status, rest/idle
  60s, final stats dump.

## Medium confidence
- `parse_chrome_ua` model extraction and sec-ch-ua construction (strings
  clear, exact branch order/padding inferred); `build_synced_identity`.
- `IGClient.__init__` cookie selection (web_cookies preferred), raw_cookie
  join, session header subset, `.instagram.com` cookie domain.
- `follow` variables (`target_user_id`, `container_module=profile`,
  `nav_chain=...via_cold_start`), success detection
  (`"following":true`, `"outgoing_request":true`, `already`).
- `like`: REST-then-GraphQL order (string order); `comment`:
  GraphQL-then-REST order.
- `extract_ig_target` / `extract_comment_text` walk keys and exclusions.
- `classify_start_failure` reason extraction (JSON find + HTML strip);
  keyword phrases are recovered verbatim.
- `load_accounts` android/web pairing by `.web.json` suffix, sessionid gate.
- `fetch_all_tasks` pagination keys (`list`/`rows`/`pages`), dedupe by id,
  reward-desc sort.

## Low confidence / main uncertainties
- All numeric literals that live in `.data`/constant tuples and were not
  recovered: Config defaults (`rest_every`, `rest_minutes`, `poll_interval`,
  `poll_timeout`, `max_pages`), CLI defaults for those flags,
  `pre_action_delay` per-action lo/hi ranges, humanizing
  `random.uniform` sleeps in follow/like/comment, page-fetch sleep,
  feedback cooldown length, request timeouts (30s assumed).
- `jwt_remaining` return unit (seconds vs hours; `main` prints `jam`).
- `classify_start_failure` keyword→kind grouping (phrases recovered,
  grouping inferred); constant tuples were not decoded.
- `extract_ig_target` exact return shape/order — reconstructed as
  `(act, username, url)` to match executor log fields act=/user=/url=.
- GraphQL `variables` shape for like/comment (`{"input": {...}}` inferred
  from `input`/`media_id`/`comment_text` strings); which comment friendly
  name is tried first (three recovered: `PolarisCommentCreateMutation`,
  `usePolarisCreateCommentMutation`, `PolarisCreateCommentMutation`).
- `_build_gql_payload` `__req` base36 encoding and empty-field filtering;
  `__s`/`__hsdp`/`__hblp`/`__sjsp` values.
- `run_executor` exact stats keys, account rotation/cooldown policy,
  whether limit/restricted stops the whole run or one account, and
  task_check response shape (`eligible`/`status`/`state`).
- `load_pr_cookie` `new` fallback key; cookie JSON shapes accepted.
- `log()` body (no string refs; plain flushed print assumed).
- `default_proxy_from_env` precedence order.
- `fetch_all_tasks` `net` param value.
- Return convention `(ok, msg)` for IG actions, incl. sentinel messages
  `FeedbackRequired` / `already` handling in the executor.

## pr_social_tui.py

# pr_social_tui.py reconstruction notes

Static evidence only (REPORT.md, methoddef map, 810 recovered strings,
function-digest string-ref order, annotated wrapper/impl pseudocode).
Original not executed; reconstruction only `py_compile`-checked, never run
against any endpoint. 21 `RECONSTRUCTION-UNCERTAIN` markers in the file.

## Per-function confidence

| Function/class | Confidence | Basis / uncertainty |
|---|---|---|
| pstate_color, clear_screen | high | string refs pin mapping & cls/clear |
| fmt_money, fmt_count | medium | `$`, `—`, `.4f` seen; exact precision/grouping inferred |
| fmt_duration, fmt_jwt | medium | unit strings (`dtk/m/j/d`, `hari/jam/kedaluwarsa/<1 jam`) pin shape, thresholds inferred |
| gradient_text, print_banner | medium | GRADIENT/BANNER_BIG/TAGLINE/versions recovered; colour order & layout inferred |
| parse_cookie_input | high | docstring + strip/json/name/value/items/`;`/`=` refs |
| cookie_summary | medium | ✓/✗, `field · karakter` pinned; parameter order uncertain |
| save_pr_cookie, save_ig_cookie | medium-high | name/value/domain, chmod, utf-8 pinned; IG filename (`ig_utama.json`) inferred |
| check_pr_cookie_valid | high | `(ok,msg,token,door)`, auth/me, headers, status/active strings |
| check_ig_cookie_valid | medium | load_accounts+IGClient.verify_session pinned; IGClient ctor signature is in core |
| validate_and_save_pr / _ig | medium-high | flow + messages pinned; `_tmp_probe.json` probe inferred; IGAccount ctor in core |
| _login_panel | high | langkah step/2, ROUNDED, PINK, hint lines |
| _ask_cookie, _ask_number | medium | prompt markup/messages pinned; masked-input mechanism & numeric bounds inferred |
| settings_flow | high | panel text, 4 prompts, summary line; bounds inferred |
| login_flow | high | string order pins full two-step flow and messages |
| fetch_platform_stats | low-medium | endpoint/params/status buckets pinned; row-shape handling & `networks/platform/headers` fallback not reproduced |
| State (+methods) | medium-high | fields from __init__ refs; log cap, stats_view defaults inferred |
| _parse_task_fields | medium | act=/user=/url=/reward= pinned; tid extraction inferred |
| classify, _prettify | medium | _TAG_RE exact; fallback heuristics & display formats partly inferred |
| apply_line | medium | stage/counter transitions from string order; exact semantics inferred |
| Dashboard (all panels) | medium | panel titles/labels/colours pinned; layout, narrow variants, row counts inferred |
| KeyReader | high | termios/tcgetattr/setcbreak/select/os.read refs |
| status_poller | low-medium | auth/me + fetch_platform_stats pinned; api session attr & 30s interval inferred |
| print_summary | medium-high | row labels/keys pinned; aggregation of gagal/feedback inferred |
| main | medium-high | all 12 CLI flags/defaults/help pinned; Config kwargs, Live refresh/screen params inferred |

## Main uncertainty areas

- Constants: colour-name→hex assignment, GRADIENT order, TUI_VERSION vs
  CORE_VERSION assignment (`2.2.4`/`16.1.3`), UA_WEB value (not in strings;
  may be `core.UA_WEB`), STAGE_LABEL/LOG_BADGE exact text.
- Core-module interfaces consumed but defined in pr_social_follow:
  `Config(...)` kwargs, `IGClient`/`IGAccount` constructors, `PRSocialAPI`
  session attribute, `run_executor` return shape. Defensive fallbacks added.
- Exact numeric bounds in settings prompts, poll interval, log/riwayat caps,
  dashboard sizing breakpoints.
- fetch_platform_stats fallback endpoints (`/api/cabinet/my-tasks` etc. are
  in strings but their role/order is not pinned by the digest).
- apply_line counter semantics (processed/total_success/session_earned)
  and classify fallback ordering for untagged lines.

## Offline debugging (2026-12-26)

Tested with dummy cookie values only and fully mocked HTTP
(`tests_offline.py`, 36 tests, requests/rich stubbed before import so no
network access is possible). Real session cookies were not used, and no
endpoint was contacted. Coverage: cookie parsing (header, Cookie-Editor
list/dict, nested `cookies`), summary masking, save/load round-trip,
validate/check PR+IG success and failure, IGClient verify/follow/like/
comment payload construction against mocked HTML/GraphQL/REST,
PRSocialAPI URL/method construction and task pagination, run_executor
dry-run/empty/no-account/daily-target/feedback paths, login_flow with
valid saved cookies, dashboard render, CLI `--help` for both modules.

Bugs found by the tests and fixed:

- `pr_social_tui.py` passed `log=` to `IGClient` (core parameter is
  `log_fn`); the TypeError fallback then passed the proxy string as the
  log function. All call sites now use `log_fn=`.
- `IGClient.verify_session` fell back to cookie values for actor/csrf,
  so an expired session still verified True. It now requires HTTP 200
  and an `actorID` present in the page.
- TUI `--max-pages` default 0 reached `fetch_all_tasks` as "fetch zero
  pages" (executor would idle forever). `max_pages<=0` now means 10.
- `fetch_platform_stats` did not read the `list` key of tasks/list.
- Dashboard never counted executor completions: `[done] #tid selesai`
  lines and executor stats keys (`completed`/`failed`/`shield_feedback`)
  are now mapped in `apply_line`/`stats_view`; task-line parsing now
  understands the executor's `[task] #7 follow @user reward=..` format.
- REST like/comment success check required exact `"status":"ok"`
  spacing; now whitespace-tolerant.
- `fetch_all_tasks` crashed on non-numeric rewards / non-int `pages`;
  `jwt_remaining` crashed on non-dict JWT payloads; `classify_start_failure`
  did not treat HTTP 429 as limit; `parse_cookie_input` mangled nested
  `{"cookies": [...]}`; `save_pr_cookie` did not create the parent dir;
  `_auth_me` assumed dict JSON; invalid proxy in TUI main raised a
  traceback; follow CLI crashed with a traceback on missing cookie file;
  executor thread exceptions were swallowed. All fixed.
- Added `requirements.txt` (`requests`, `rich`) and a friendly
  missing-`requests` message in the follow module.

Still not verifiable without live sessions: real endpoint response
shapes (auth/me, tasks/list row fields, task_check eligibility),
GraphQL variables/doc_id resolution against current IG bundles, exact
delay/timeout defaults, and behavioral equivalence with the original.

## Detailed logging (added 2026-12-26, new code)

New module `pr_social_logging.py`, shared by both modules. This is an
addition requested after reconstruction, not recovered original behavior.

- File-first rotating log: `pr_social_debug.log` in the current working
  directory by default (2 MiB x 5 backups), so dashboard rendering is
  never corrupted. Format: timestamp, level, logger, thread, function.
- Control: `--verbose` / `--debug` (DEBUG level; default INFO),
  `--log-file PATH`, env `PR_SOCIAL_LOG_LEVEL` and `PR_SOCIAL_LOG_FILE`.
  Example: `python run.py --debug` or
  `python pr_social_follow.py --debug --log-file debug.log`.
- **Full session log on exit (default ON):** log lines are also kept in
  an in-memory buffer; when the program stops for any reason — normal
  exit, `q`/Esc quit key, Ctrl+C, or an unhandled exception — after the
  dashboard closes the complete session log is printed to the terminal
  between `LOG SESI LENGKAP` / `AKHIR LOG SESI` headers with the log
  file path, so everything can be read/scrolled without opening the
  file. Lines already dumped are not repeated. Opt out with
  `--no-show-log-on-exit` or env `PR_SOCIAL_NO_SHOW_LOG_ON_EXIT=1`.
- Coverage: startup/config summary (masked), cookie parse/save/load/
  validate outcomes (field names only, never values), every HTTP request
  (method, host+path, status, elapsed, response size; truncated redacted
  body snippet at DEBUG), task lifecycle (fetch count, start/check/cancel
  with task id and failure classification), IG verify/follow/like/comment
  path taken (GraphQL vs REST) with feedback/rate-limit detection,
  executor decisions (delay chosen, daily target, stop reason), and full
  tracebacks (`logger.exception`) at previously swallowed exception sites.
- Redaction: a formatter-level filter masks `sessionid`, `csrftoken`,
  `token`/JWT, `door`, `fb_dtsg`, `lsd`, `Authorization`/`Cookie`
  headers, and proxy passwords in every record, including tracebacks
  and the exit dump. Proxy is logged host:port only; account label and
  `ds_user_id` are logged only as already displayed by the program.
- Reporting an error: send the `pr_social_debug.log` file (or copy the
  exit dump from the terminal). **Never send cookies** — the log is
  designed to be safe to share, cookies are not.
- Tests: `tests_offline.py` now has 46 tests (10 logging tests: file
  creation, rotation config, redaction of all secret shapes, HTTP
  logging + snippet redaction, exception traceback capture, debug/env
  flag parsing, exit dump on normal/Ctrl+C/exception paths with no
  duplicate lines, opt-out flag/env, `--help` flags). All offline with
  dummy data and mocked HTTP; no endpoint contacted.
