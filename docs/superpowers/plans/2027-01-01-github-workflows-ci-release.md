# GitHub Actions CI & Release Workflows Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a `main` branch CI GitHub Actions workflow (`.github/workflows/ci.yml`), a tag-driven Draft Release workflow (`.github/workflows/release.yml`), and a locally testable macOS release packaging script (`scripts/package-release.sh`) with automated verification (`scripts/test-release-workflow.sh`).

**Architecture:** Packaging and version-validation logic live in a self-contained bash script (`scripts/package-release.sh`) that validates SemVer tags against `AppSupport/Info.plist`, delegates `.app` assembly to `scripts/bundle-app.sh`, creates `.zip` (`ditto`), clean `.dmg` (`hdiutil` with `/Applications` symlink), and `SHA256SUMS.txt` (`shasum`), and verifies all outputs. Two thin GitHub Actions workflows (`ci.yml` and `release.yml`) configure the `macos-15` Xcode toolchain (`DEVELOPER_DIR`), SwiftPM `.build` caching, tests, packaging, and Draft GitHub Release publishing via pre-installed `gh` CLI. A standalone verification suite (`scripts/test-release-workflow.sh`) tests the packaging script, YAML workflow contracts (via macOS Ruby `YAML.safe_load`), and the live `release.yml` publishing script against a mock `gh` harness.

**Tech Stack:** GitHub Actions (`macos-15`, `actions/checkout@v4`, `actions/cache@v4`, GitHub CLI `gh`), macOS Bash 3.2+ (`set -euo pipefail`), macOS native tools (`plutil`, `codesign`, `lipo`, `ditto`, `hdiutil`, `shasum`, `ruby`), SwiftPM (`swift test`, `scripts/bundle-app.sh`).

**Spec:** [docs/superpowers/specs/2027-01-01-github-workflows-ci-release-design.md](../specs/2027-01-01-github-workflows-ci-release-design.md)

## Global Constraints

- **Isolated worktree & strict serial execution**: Follow `.agents/rules/rules.md` — execute strictly serially (Task 1 → Task 2 → Task 3) on branch `feat/github-workflows` inside `.worktrees/github-workflows`; never modify implementation files directly on `main`.
- **Single-arch Ad-hoc Release scope (YAGNI)**: Build Apple Silicon (`arm64`) only with Ad-hoc signing (`CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"`); no Apple Developer ID notarization, no Universal/`x86_64` build, no custom Finder AppleScript DMG layout, no `.github/actions/` composite action, and no changes to Swift source files or `Package.swift`.
- **macOS Bash 3.2 compatibility**: All shell scripts and workflow `run:` blocks must run cleanly under `/bin/bash` (Bash 3.2 on macOS) with `set -euo pipefail` — never expand potentially empty arrays under `set -u`, and quote all path variables.
- **Zero third-party CLI or Action dependencies beyond official GitHub Actions**: Use only `actions/checkout@v4`, `actions/cache@v4`, runner-preinstalled `gh` CLI, and macOS native tools (`plutil`, `codesign`, `lipo`, `ditto`, `hdiutil`, `shasum`, `ruby`).
- **Xcode `DEVELOPER_DIR` export**: Both `ci.yml` and `release.yml` must export `DEVELOPER_DIR="$(xcode-select -p)"` into `$GITHUB_ENV` before running `swift test` or `bundle-app.sh` so `Package.swift`'s CLT testing-plugin fallback (`useCLTTestingPluginFallback`) is guaranteed disabled on GitHub Actions `macos-15`.
- **Exact artifact filenames & Release Notes contract**:
  - Artifacts: `JustHighlights-<tag>-macos-arm64.dmg`, `JustHighlights-<tag>-macos-arm64.zip`, `SHA256SUMS.txt` (basenames only).
  - SemVer tag regex: `^v([0-9]+\.[0-9]+\.[0-9]+)(-[0-9A-Za-z.-]+)?$`; base version (`BASH_REMATCH[1]`) must equal `CFBundleShortVersionString` in `AppSupport/Info.plist`.
  - Releases are always created as Draft (`--draft`), auto-marked `--prerelease` when tag contains `-`, include `--generate-notes` plus custom header documenting macOS 14.0+ / Apple Silicon, `.dmg` / `.zip` install steps, `xattr -cr /Applications/JustHighlights.app`, and `shasum -a 256 -c SHA256SUMS.txt`.

## Review Focus

1. **macOS Bash 3.2 `set -u` safety and paths with spaces**: Both `scripts/package-release.sh` and `release.yml`'s publish step must work under macOS `/bin/bash` (`set -euo pipefail`) without empty-array `unbound variable` crashes and must handle `--output-dir` paths containing spaces. *(Pinned in Task 1 & Task 3)*
2. **No leaked temp directories or mounted DMG volumes & safe output-dir cleanup**: Packaging must clean its `mktemp -d` staging directory via `trap`, and writing to `--output-dir` must remove/overwrite only the 3 target artifact filenames without deleting unrelated files in that directory. *(Pinned in Task 1)*
3. **Release publishing idempotency vs published-release protection vs `gh` API errors**: Re-running on an existing Draft release must call `gh release upload --clobber`; running on an already-published release (`isDraft == false`) must exit non-zero without uploading; unexpected `gh release view` errors (auth/network, stderr without `release not found`) must fail without falling through to `gh release create`. *(Pinned in Task 3 via mock-`gh` execution of the real `release.yml` publish step)*
4. **`Package.swift` CLT fallback guard & workflow trigger/concurrency contracts**: `ci.yml` and `release.yml` must export `DEVELOPER_DIR="$(xcode-select -p)"` before `swift test`; `ci.yml` must cancel in-progress PR runs but never `main` push runs; `release.yml` must run `--verify-tag-only` before `swift test` and never cancel in-progress runs. *(Pinned in Task 2 & Task 3)*
5. **Architecture & integrity guards before publishing**: Non-`arm64` executables, missing `.app` bundles, mismatched `Info.plist` versions, and malformed tags must all fail with clear stderr diagnostics before producing release archives. *(Pinned in Task 1)*

## File Structure

- `scripts/package-release.sh` — Executable bash script handling SemVer tag + `Info.plist` version verification (`--verify-tag-only`), Release `.app` build delegation (`scripts/bundle-app.sh`, optional `--skip-build`), `codesign` & `lipo -archs` (`arm64`) verification, `.zip` (`ditto`), clean `.dmg` (`hdiutil` + `/Applications` symlink + `hdiutil verify`), and `SHA256SUMS.txt` generation + verification.
- `scripts/test-release-workflow.sh` — Executable local test suite verifying `scripts/package-release.sh` (Task 1), `.github/workflows/ci.yml` contracts (Task 2), and `.github/workflows/release.yml` contracts + mock-`gh` end-to-end execution of the real publish step (Task 3).
- `.github/workflows/ci.yml` — `main` branch CI workflow (`push` to `main` + `pull_request` to `main` + `workflow_dispatch`) running `swift test`, `BUILD_CONFIG=release CODESIGN_IDENTITY="-" ./scripts/bundle-app.sh`, and `codesign --verify --deep --strict`.
- `.github/workflows/release.yml` — Tag-triggered (`v[0-9]*.[0-9]*.[0-9]*`) Draft GitHub Release workflow running fail-fast version check, `swift test`, `./scripts/package-release.sh`, Release Notes header generation, and safe Draft Release creation/update via `gh`.

---

### Task 1: Release Packaging & Version Verification Script (`scripts/package-release.sh`)

**Files:**
- Create: `scripts/package-release.sh`
- Create: `scripts/test-release-workflow.sh`

**Interfaces:**
- Consumes: Existing `scripts/bundle-app.sh` (`BUILD_CONFIG=release CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"`) and `AppSupport/Info.plist` (`CFBundleShortVersionString`).
- Produces: Executable `scripts/package-release.sh` supporting:
  - `--tag <tag>` (required): SemVer tag matching `^v([0-9]+\.[0-9]+\.[0-9]+)(-[0-9A-Za-z.-]+)?$`
  - `--output-dir <dir>` (optional, default `build/release`)
  - `--verify-tag-only` (optional): validates tag syntax & `Info.plist` `CFBundleShortVersionString` match and exits `0`
  - `--skip-build` (optional): skips calling `scripts/bundle-app.sh` and packages `--app-bundle` directly
  - `--info-plist <path>` (optional, default `AppSupport/Info.plist`)
  - `--app-bundle <path>` (optional, default `build/JustHighlights.app`)
  - Outputs in `--output-dir`: `JustHighlights-<tag>-macos-arm64.dmg`, `JustHighlights-<tag>-macos-arm64.zip`, `SHA256SUMS.txt`.

- [ ] **Step 1: Write the failing test suite for `scripts/package-release.sh` in `scripts/test-release-workflow.sh`**

Create executable `scripts/test-release-workflow.sh` (`#!/usr/bin/env bash`, `set -euo pipefail`) with cleanup `trap` (for temp dirs and any mounted test DMG) containing these tests:
1. `test_package_script_syntax`: `bash -n scripts/package-release.sh` exits `0` and file is executable (`[[ -x scripts/package-release.sh ]]`).
2. `test_verify_tag_matches_info_plist`: creates a temp `Info.plist` with `CFBundleShortVersionString = 1.21.1`; asserts `--tag v1.21.1 --info-plist <tmp> --verify-tag-only` exits `0`, and `--tag v1.21.1-beta.1 --info-plist <tmp> --verify-tag-only` exits `0`.
3. `test_verify_tag_rejects_mismatch_and_invalid_formats`:
   - `--tag v9.9.9 --info-plist <tmp> --verify-tag-only` exits non-zero and stderr mentions `1.21.1` and `9.9.9`.
   - `--tag 1.21.1 --info-plist <tmp> --verify-tag-only` exits non-zero (missing leading `v`).
   - `--tag v1.21.1_bad --info-plist <tmp> --verify-tag-only` exits non-zero (invalid suffix).
   - Missing `--tag` exits non-zero; unknown flag `--bogus` exits non-zero.
4. `test_package_rejects_missing_app_and_non_arm64_binary`:
   - `--tag v1.21.1 --skip-build --app-bundle <nonexistent>` exits non-zero.
   - Builds a tiny dummy signed `.app` whose `Contents/MacOS/JustHighlightsApp` is compiled for `x86_64` (or, if `clang -arch x86_64` is unavailable, uses a minimal stub executable/lipo check) — verify `clang -arch x86_64` creates a valid Mach-O `x86_64` executable in a temp `.app`, ad-hoc signs it with `codesign --force --deep --sign -`, and asserts `--tag v1.21.1 --info-plist <tmp> --skip-build --app-bundle <x86_app> --output-dir <out>` exits non-zero with stderr mentioning `arm64`.
5. `test_package_creates_verified_dmg_zip_and_checksums_preserving_unrelated_files`:
   - Builds a minimal valid `arm64` Mach-O executable (`clang -arch arm64` tiny `int main(void){return 0;}`) inside a temp `JustHighlights.app` bundle (`Contents/MacOS/JustHighlightsApp` + `Contents/Info.plist`), ad-hoc signs it (`codesign --force --deep --sign -`).
   - Creates an output directory whose path **contains spaces** (e.g., `"${TMP_ROOT}/release output dir"`) and places an unrelated sentinel file `keep-me.txt` inside it.
   - Runs `./scripts/package-release.sh --tag v1.21.1 --info-plist <tmp> --skip-build --app-bundle <arm64_app> --output-dir "${OUT_DIR}"`.
   - Asserts:
     - `keep-me.txt` still exists untouched in `${OUT_DIR}`.
     - `JustHighlights-v1.21.1-macos-arm64.dmg`, `JustHighlights-v1.21.1-macos-arm64.zip`, and `SHA256SUMS.txt` exist in `${OUT_DIR}`.
     - `SHA256SUMS.txt` contains exactly 2 lines referencing basenames only (no `/` path separators), and `(cd "${OUT_DIR}" && shasum -a 256 -c SHA256SUMS.txt)` exits `0`.
     - `hdiutil verify "${OUT_DIR}/JustHighlights-v1.21.1-macos-arm64.dmg"` exits `0`.
     - Mounting the DMG read-only (`hdiutil attach -nobrowse -readonly -mountpoint <mnt>`) reveals `JustHighlights.app` (passing `codesign --verify --deep --strict`) and a symbolic link `Applications` whose `readlink` equals `/Applications`, then cleanly detaches via `hdiutil detach`.
     - Extracting the `.zip` with `ditto -x -k` into a temp directory yields `JustHighlights.app` passing `codesign --verify --deep --strict`.

- [ ] **Step 2: Run the test script to verify RED failure**

Run: `chmod +x scripts/test-release-workflow.sh && ./scripts/test-release-workflow.sh`
Expected: FAIL because `scripts/package-release.sh` does not exist yet.

- [ ] **Step 3: Implement `scripts/package-release.sh`**

Create executable `scripts/package-release.sh` (`#!/usr/bin/env bash`, `set -euo pipefail`):
- Parse `--tag`, `--output-dir`, `--verify-tag-only`, `--skip-build`, `--info-plist`, `--app-bundle` with strict argument checking (missing value or unknown flag → usage to stderr + exit `1`).
- Validate `TAG` against `^v([0-9]+\.[0-9]+\.[0-9]+)(-[0-9A-Za-z.-]+)?$`, extract `TAG_BASE_VERSION="${BASH_REMATCH[1]}"`.
- Extract `CFBundleShortVersionString` from `INFO_PLIST` via `plutil -extract CFBundleShortVersionString raw "${INFO_PLIST}"`; fail with clear message if missing or `TAG_BASE_VERSION != PLIST_VERSION`.
- If `VERIFY_TAG_ONLY -eq 1`: print confirmation and `exit 0`.
- If `SKIP_BUILD -eq 0`: run `BUILD_CONFIG=release CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}" "${ROOT_DIR}/scripts/bundle-app.sh"`.
- Verify `${APP_BUNDLE}` exists as directory, run `codesign --verify --deep --strict "${APP_BUNDLE}"`, verify `${APP_BUNDLE}/Contents/MacOS/JustHighlightsApp` is executable and `lipo -archs` contains `arm64` (`grep -qw arm64`).
- Create `${OUTPUT_DIR}` (`mkdir -p`) and remove only the 3 target filenames (`${DMG_NAME}`, `${ZIP_NAME}`, `${CHECKSUM_NAME}`) if pre-existing.
- Package `.zip` via `ditto -c -k --sequesterRsrc --keepParent "${APP_BUNDLE}" "${OUTPUT_DIR}/${ZIP_NAME}"`.
- Package clean `.dmg` in `STAGING_DIR="$(mktemp -d)"` with `trap 'rm -rf "${STAGING_DIR}"' EXIT`:
  - `ditto "${APP_BUNDLE}" "${STAGING_DIR}/JustHighlights.app"`
  - `ln -s /Applications "${STAGING_DIR}/Applications"`
  - `hdiutil create -volname "JustHighlights ${TAG}" -srcfolder "${STAGING_DIR}" -ov -format UDZO "${OUTPUT_DIR}/${DMG_NAME}"`
  - `hdiutil verify "${OUTPUT_DIR}/${DMG_NAME}"`
- Generate & verify `SHA256SUMS.txt` using basenames only inside subshell `(cd "${OUTPUT_DIR}" && shasum -a 256 "${DMG_NAME}" "${ZIP_NAME}" > "${CHECKSUM_NAME}" && shasum -a 256 -c "${CHECKSUM_NAME}")`.

- [ ] **Step 4: Run test suite to verify GREEN**

Run: `chmod +x scripts/package-release.sh && ./scripts/test-release-workflow.sh`
Expected: PASS — all Task 1 packaging and version-verification tests pass with 0 failures.

- [ ] **Step 5: Commit Task 1**

```bash
git add scripts/package-release.sh scripts/test-release-workflow.sh
git commit -m "feat(release): add local release packaging and tag verification script"
```

---

### Task 2: `main` Branch CI Workflow (`.github/workflows/ci.yml`)

**Files:**
- Create: `.github/workflows/ci.yml`
- Modify: `scripts/test-release-workflow.sh`

**Interfaces:**
- Consumes: Existing `Package.swift`, `Package.resolved`, `scripts/bundle-app.sh`.
- Produces: `.github/workflows/ci.yml` (`name: CI`, job `test-and-bundle`) running `swift test`, `BUILD_CONFIG=release CODESIGN_IDENTITY="-" ./scripts/bundle-app.sh`, and `codesign --verify --deep --strict build/JustHighlights.app` on `macos-15`.

- [ ] **Step 1: Add failing CI workflow YAML contract test to `scripts/test-release-workflow.sh`**

Append `test_ci_workflow_contract` to `scripts/test-release-workflow.sh` using macOS built-in `ruby -ryaml` (`YAML.safe_load(File.read('.github/workflows/ci.yml'), aliases: true)`) asserting:
- File `.github/workflows/ci.yml` exists and parses cleanly as valid YAML.
- `name == "CI"`.
- Trigger block (`on` — handle YAML 1.1 boolean key `true` or string `"on"`):
  - `push.branches == ["main"]`
  - `pull_request.branches == ["main"]`
  - includes `workflow_dispatch`
- `permissions == { "contents" => "read" }`.
- `concurrency`:
  - `group` references `github.workflow` and `github.ref`
  - `cancel-in-progress` equals `${{ github.event_name == 'pull_request' }}`
- Job `test-and-bundle`:
  - `runs-on == "macos-15"`
  - `timeout-minutes == 30`
  - Uses `actions/checkout@v4` and `actions/cache@v4` (path `.build`, key references `runner.os`, `runner.arch`, `steps.toolchain.outputs.fingerprint`, `hashFiles('Package.resolved')`).
  - Has a toolchain step (`id: toolchain`) appearing **before** `swift test` that exports `DEVELOPER_DIR="$(xcode-select -p)"` into `$GITHUB_ENV` and outputs `fingerprint` into `$GITHUB_OUTPUT` using `xcodebuild -version` + `swift --version`.
  - Runs `swift test` before `BUILD_CONFIG=release CODESIGN_IDENTITY="-" ./scripts/bundle-app.sh` and `codesign --verify --deep --strict build/JustHighlights.app`.

- [ ] **Step 2: Run test suite to verify RED failure**

Run: `./scripts/test-release-workflow.sh`
Expected: FAIL because `.github/workflows/ci.yml` does not exist yet.

- [ ] **Step 3: Create `.github/workflows/ci.yml`**

Create `.github/workflows/ci.yml` matching Spec Section 4.1 exactly:
- `name: CI`
- `on`: `push: branches: [main]`, `pull_request: branches: [main]`, `workflow_dispatch:`
- `permissions: contents: read`
- `concurrency`: `group: ci-${{ github.workflow }}-${{ github.ref }}`, `cancel-in-progress: ${{ github.event_name == 'pull_request' }}`
- `jobs.test-and-bundle`: `runs-on: macos-15`, `timeout-minutes: 30`, steps:
  1. `actions/checkout@v4`
  2. `Configure Xcode toolchain` (`id: toolchain`, `shell: bash`): export `DEVELOPER_DIR="$(xcode-select -p)"` to `$GITHUB_ENV`, print `xcodebuild -version` and `swift --version`, write 12-char SHA256 `fingerprint` to `$GITHUB_OUTPUT`.
  3. `Cache SwiftPM build` (`actions/cache@v4`): `path: .build`, key & restore-keys using `runner.os`, `runner.arch`, `steps.toolchain.outputs.fingerprint`, and `hashFiles('Package.resolved')`.
  4. `Run test suite` (`shell: bash`): `swift test`.
  5. `Build and verify Release app bundle` (`shell: bash`):
     ```bash
     BUILD_CONFIG=release CODESIGN_IDENTITY="-" ./scripts/bundle-app.sh
     codesign --verify --deep --strict build/JustHighlights.app
     ```

- [ ] **Step 4: Run test suite to verify GREEN**

Run: `./scripts/test-release-workflow.sh`
Expected: PASS — all Task 1 + Task 2 tests pass.

- [ ] **Step 5: Commit Task 2**

```bash
git add .github/workflows/ci.yml scripts/test-release-workflow.sh
git commit -m "ci: add main branch push and pull request verification workflow"
```

---

### Task 3: Tag Release Workflow (`.github/workflows/release.yml`) & End-to-End Verification

**Files:**
- Create: `.github/workflows/release.yml`
- Modify: `scripts/test-release-workflow.sh`

**Interfaces:**
- Consumes: `scripts/package-release.sh` (from Task 1), `Package.swift`, `Package.resolved`, runner-preinstalled `gh` CLI (`GITHUB_TOKEN`).
- Produces: `.github/workflows/release.yml` (`name: Release`, job `release`) triggered by `v[0-9]*.[0-9]*.[0-9]*` tags that verifies tag/plist alignment, runs `swift test`, builds & packages `.dmg` + `.zip` + `SHA256SUMS.txt`, and creates/updates a Draft GitHub Release safely.

- [ ] **Step 1: Add failing Release workflow YAML contract test & mock-`gh` publish-step behavior tests to `scripts/test-release-workflow.sh`**

Append two test functions to `scripts/test-release-workflow.sh`:

1. `test_release_workflow_contract`: parses `.github/workflows/release.yml` via `ruby -ryaml` and asserts:
   - `name == "Release"`.
   - `on.push.tags == ["v[0-9]*.[0-9]*.[0-9]*"]`.
   - `permissions == { "contents" => "write" }`.
   - `concurrency`: `group` references `github.ref`, `cancel-in-progress == false`.
   - Job `release`: `runs-on == "macos-15"`, `timeout-minutes == 40`.
   - Step order invariants:
     1. `actions/checkout@v4` with `with.fetch-depth == 0`.
     2. Fail-fast `./scripts/package-release.sh --tag "${GITHUB_REF_NAME}" --verify-tag-only` appears **before** `swift test`.
     3. Toolchain step (`id: toolchain`) exports `DEVELOPER_DIR="$(xcode-select -p)"` into `$GITHUB_ENV` and outputs `fingerprint` **before** `swift test`.
     4. `actions/cache@v4` caches `.build` with toolchain fingerprint + `Package.resolved`.
     5. `swift test` runs **before** `./scripts/package-release.sh --tag "${GITHUB_REF_NAME}" --output-dir build/release`.
     6. Publish step (`id: publish-release`) has `env.GH_TOKEN == "${{ secrets.GITHUB_TOKEN }}"` and `shell == "bash"`.

2. `test_release_publish_step_behavior_with_mock_gh`: extracts the exact `run` script of the `publish-release` step from `.github/workflows/release.yml` via `ruby -ryaml` and executes it under `/bin/bash -euo pipefail` in a temp working directory with dummy artifact files and a mock `gh` executable prepended to `PATH`, verifying all 5 behavioral cases:
   - **Case A (New stable tag `v1.21.1`, `gh release view` exits 1 with `release not found`)**: exits `0`; invokes `gh release create v1.21.1 ... --draft --title v1.21.1 --notes-file ... --generate-notes` with all 3 artifact paths and **without** `--prerelease`; generated notes file contains `macOS 14.0`, `Apple Silicon`, `xattr -cr /Applications/JustHighlights.app`, and `shasum -a 256 -c SHA256SUMS.txt`.
   - **Case B (New prerelease tag `v1.22.0-beta.1`, `gh release view` exits 1 with `Release not found`)**: exits `0`; invokes `gh release create v1.22.0-beta.1 ... --draft ... --prerelease` (case-insensitive `release not found` handling + Bash 3.2-safe `GH_ARGS`).
   - **Case C (Existing Draft release, `gh release view` exits 0 with `true`)**: exits `0`; invokes `gh release upload v1.21.1 --clobber` with all 3 artifact paths and does **not** invoke `gh release create`.
   - **Case D (Existing Published release, `gh release view` exits 0 with `false`)**: exits non-zero; stderr states release is already published; invokes neither `gh release create` nor `gh release upload`.
   - **Case E (Unexpected `gh` auth/network error, `gh release view` exits 1 with `HTTP 502 Bad Gateway`)**: exits non-zero; propagates error to stderr; invokes neither `gh release create` nor `gh release upload`.

- [ ] **Step 2: Run test suite to verify RED failure**

Run: `./scripts/test-release-workflow.sh`
Expected: FAIL because `.github/workflows/release.yml` does not exist yet.

- [ ] **Step 3: Create `.github/workflows/release.yml`**

Create `.github/workflows/release.yml` matching Spec Section 4.3:
- `name: Release`
- `on: push: tags: ['v[0-9]*.[0-9]*.[0-9]*']`
- `permissions: contents: write`
- `concurrency: group: release-${{ github.ref }}`, `cancel-in-progress: false`
- `jobs.release`: `runs-on: macos-15`, `timeout-minutes: 40`, steps:
  1. `actions/checkout@v4` with `fetch-depth: 0`
  2. `Verify release tag matches Info.plist` (`shell: bash`): `./scripts/package-release.sh --tag "${GITHUB_REF_NAME}" --verify-tag-only`
  3. `Configure Xcode toolchain` (`id: toolchain`, `shell: bash`): export `DEVELOPER_DIR="$(xcode-select -p)"`, print versions, write 12-char SHA256 `fingerprint` to `$GITHUB_OUTPUT`.
  4. `Cache SwiftPM build` (`actions/cache@v4`, same `.build` key structure as `ci.yml`).
  5. `Run test suite` (`shell: bash`): `swift test`.
  6. `Build and package release artifacts` (`shell: bash`): `./scripts/package-release.sh --tag "${GITHUB_REF_NAME}" --output-dir build/release`.
  7. `Create or update Draft GitHub Release` (`id: publish-release`, `shell: bash`, `env: GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}`):
     - Writes `build/release/release-notes-header.md` containing system requirements (macOS 14.0+, Apple Silicon `arm64`), `.dmg` drag-to-Applications / `.zip` install steps, `xattr -cr /Applications/JustHighlights.app` Gatekeeper instructions, and `shasum -a 256 -c SHA256SUMS.txt` checksum verification command.
     - Checks `gh release view "${TAG}" --json isDraft --jq '.isDraft'` capturing stdout, stderr, and exit code safely under `set -euo pipefail`:
       - `status == 0` and `isDraft == "false"` → fail loudly (`Release ${TAG} is already published; refusing to overwrite.`).
       - `status == 0` and `isDraft == "true"` → `gh release upload "${TAG}" --clobber "${DMG_PATH}" "${ZIP_PATH}" "${CHECKSUMS_PATH}"`.
       - `status != 0` and stderr matches `release not found` (`grep -qi "release not found"`) → construct Bash 3.2-safe `GH_ARGS=(release create "${TAG}" "${DMG_PATH}" "${ZIP_PATH}" "${CHECKSUMS_PATH}" --draft --title "${TAG}" --notes-file "${NOTES_FILE}" --generate-notes)`, append `--prerelease` if `[[ "${TAG}" == *-* ]]`, run `gh "${GH_ARGS[@]}"`.
       - Any other error → print captured stderr and exit `1`.

- [ ] **Step 4: Run full local verification suite (workflow tests + Swift tests + real end-to-end Release packaging)**

Run:
1. `./scripts/test-release-workflow.sh`
   Expected: PASS — all packaging, YAML contract, and mock-`gh` publish behavior tests pass.
2. Full Swift test suite (`swift test`, or on CLT-only machines where default SDK lacks SwiftUI: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test`)
   Expected: PASS — all 6 Swift test targets pass with 0 failures.
3. Full end-to-end packaging run against current `Info.plist` version (`v1.21.1`):
   ```bash
   E2E_OUT="$(mktemp -d)"
   ./scripts/package-release.sh --tag v1.21.1 --output-dir "${E2E_OUT}"
   ls -la "${E2E_OUT}"
   rm -rf "${E2E_OUT}"
   ```
   Expected: PASS — compiles Release `JustHighlightsApp`, assembles & signs `build/JustHighlights.app`, produces verified `JustHighlights-v1.21.1-macos-arm64.dmg`, `JustHighlights-v1.21.1-macos-arm64.zip`, and `SHA256SUMS.txt`.

- [ ] **Step 5: Commit Task 3**

```bash
git add .github/workflows/release.yml scripts/test-release-workflow.sh
git commit -m "ci: add tag-triggered draft GitHub Release workflow"
```
