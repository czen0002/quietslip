#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGE_SCRIPT="${ROOT_DIR}/scripts/package-release.sh"
CI_WORKFLOW="${ROOT_DIR}/.github/workflows/ci.yml"
RELEASE_WORKFLOW="${ROOT_DIR}/.github/workflows/release.yml"

TMP_ROOT="$(mktemp -d)"
MOUNTED_DMG_DIR=""
TESTS_RUN=0

cleanup() {
    if [[ -n "${MOUNTED_DMG_DIR}" ]]; then
        hdiutil detach "${MOUNTED_DMG_DIR}" >/dev/null 2>&1 || hdiutil detach -force "${MOUNTED_DMG_DIR}" >/dev/null 2>&1 || true
        MOUNTED_DMG_DIR=""
    fi
    if [[ -n "${TMP_ROOT}" && -d "${TMP_ROOT}" ]]; then
        rm -rf "${TMP_ROOT}"
    fi
}
trap cleanup EXIT

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

write_test_info_plist() {
    local plist_path="$1"
    local short_version="$2"
    cat > "${plist_path}" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>QuietslipApp</string>
    <key>CFBundleIdentifier</key>
    <string>io.github.czen0002.quietslip.test</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Quietslip</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${short_version}</string>
    <key>CFBundleVersion</key>
    <string>1</string>
</dict>
</plist>
EOF
}

create_dummy_signed_app() {
    local app_dir="$1"
    local arch="$2"
    local short_version="$3"
    local src_file="${TMP_ROOT}/dummy_${arch}.c"

    mkdir -p "${app_dir}/Contents/MacOS"
    write_test_info_plist "${app_dir}/Contents/Info.plist" "${short_version}"

    printf 'int main(void) { return 0; }\n' > "${src_file}"
    clang -arch "${arch}" "${src_file}" -o "${app_dir}/Contents/MacOS/QuietslipApp"
    codesign --force --deep --sign - "${app_dir}" >/dev/null 2>&1
}

expect_failure() {
    local stderr_file="$1"
    shift
    local rc=0
    set +e
    "$@" >/dev/null 2>"${stderr_file}"
    rc=$?
    set -e
    if [[ "${rc}" -eq 0 ]]; then
        fail "expected non-zero exit code for command: $*"
    fi
}

assert_file_contains() {
    local file_path="$1"
    local needle="$2"
    if ! grep -Fq -- "${needle}" "${file_path}"; then
        fail "expected '${needle}' in ${file_path}, got: $(cat "${file_path}")"
    fi
}

run_test() {
    local test_name="$1"
    TESTS_RUN=$((TESTS_RUN + 1))
    echo "==> Running ${test_name}..."
    "${test_name}"
    echo "PASS: ${test_name}"
}

test_package_script_syntax() {
    [[ -f "${PACKAGE_SCRIPT}" ]] || fail "${PACKAGE_SCRIPT} does not exist"
    [[ -x "${PACKAGE_SCRIPT}" ]] || fail "${PACKAGE_SCRIPT} is not executable"
    bash -n "${PACKAGE_SCRIPT}"
}

test_verify_tag_matches_info_plist() {
    local plist="${TMP_ROOT}/match-Info.plist"
    write_test_info_plist "${plist}" "1.21.1"

    "${PACKAGE_SCRIPT}" --tag v1.21.1 --info-plist "${plist}" --verify-tag-only >/dev/null
    "${PACKAGE_SCRIPT}" --tag v1.21.1-beta.1 --info-plist "${plist}" --verify-tag-only >/dev/null
}

test_verify_tag_rejects_mismatch_and_invalid_formats() {
    local plist="${TMP_ROOT}/reject-Info.plist"
    local err_file="${TMP_ROOT}/reject.err"
    write_test_info_plist "${plist}" "1.21.1"

    expect_failure "${err_file}" "${PACKAGE_SCRIPT}" --tag v9.9.9 --info-plist "${plist}" --verify-tag-only
    assert_file_contains "${err_file}" "1.21.1"
    assert_file_contains "${err_file}" "9.9.9"

    expect_failure "${err_file}" "${PACKAGE_SCRIPT}" --tag 1.21.1 --info-plist "${plist}" --verify-tag-only
    expect_failure "${err_file}" "${PACKAGE_SCRIPT}" --tag v1.21.1_bad --info-plist "${plist}" --verify-tag-only
    expect_failure "${err_file}" "${PACKAGE_SCRIPT}" --info-plist "${plist}" --verify-tag-only
    expect_failure "${err_file}" "${PACKAGE_SCRIPT}" --tag v1.21.1 --bogus
    expect_failure "${err_file}" "${PACKAGE_SCRIPT}" --tag
}

test_package_rejects_missing_app_and_non_arm64_binary() {
    local plist="${TMP_ROOT}/arch-Info.plist"
    local err_file="${TMP_ROOT}/arch.err"
    local out_dir="${TMP_ROOT}/arch-out"
    local x86_app="${TMP_ROOT}/x86/Quietslip.app"

    write_test_info_plist "${plist}" "1.21.1"

    expect_failure "${err_file}" "${PACKAGE_SCRIPT}" \
        --tag v1.21.1 \
        --info-plist "${plist}" \
        --skip-build \
        --app-bundle "${TMP_ROOT}/does-not-exist/Quietslip.app" \
        --output-dir "${out_dir}"

    create_dummy_signed_app "${x86_app}" "x86_64" "1.21.1"

    expect_failure "${err_file}" "${PACKAGE_SCRIPT}" \
        --tag v1.21.1 \
        --info-plist "${plist}" \
        --skip-build \
        --app-bundle "${x86_app}" \
        --output-dir "${out_dir}"
    assert_file_contains "${err_file}" "arm64"
}

test_package_creates_verified_dmg_zip_and_checksums_preserving_unrelated_files() {
    local plist="${TMP_ROOT}/pkg-Info.plist"
    local arm64_app="${TMP_ROOT}/arm64/Quietslip.app"
    local out_dir="${TMP_ROOT}/release output dir"
    local sentinel="${out_dir}/keep-me.txt"
    local dmg_name="Quietslip-v1.21.1-macos-arm64.dmg"
    local zip_name="Quietslip-v1.21.1-macos-arm64.zip"
    local dmg_path="${out_dir}/${dmg_name}"
    local zip_path="${out_dir}/${zip_name}"
    local sums_path="${out_dir}/SHA256SUMS.txt"
    local mount_point="${TMP_ROOT}/dmg mount point"
    local unzip_dir="${TMP_ROOT}/unzip output dir"

    write_test_info_plist "${plist}" "1.21.1"
    create_dummy_signed_app "${arm64_app}" "arm64" "1.21.1"

    mkdir -p "${out_dir}"
    printf 'preserve-this-sentinel\n' > "${sentinel}"
    printf 'stale-checksum-line\n' > "${sums_path}"

    "${PACKAGE_SCRIPT}" \
        --tag v1.21.1 \
        --info-plist "${plist}" \
        --skip-build \
        --app-bundle "${arm64_app}" \
        --output-dir "${out_dir}"

    [[ -f "${sentinel}" ]] || fail "sentinel file ${sentinel} was deleted"
    [[ "$(cat "${sentinel}")" == "preserve-this-sentinel" ]] || fail "sentinel file content was modified"

    [[ -f "${dmg_path}" ]] || fail "expected DMG not found at ${dmg_path}"
    [[ -f "${zip_path}" ]] || fail "expected ZIP not found at ${zip_path}"
    [[ -f "${sums_path}" ]] || fail "expected SHA256SUMS.txt not found at ${sums_path}"

    local line_count
    line_count="$(wc -l < "${sums_path}" | tr -d '[:space:]')"
    [[ "${line_count}" -eq 2 ]] || fail "expected 2 lines in SHA256SUMS.txt, got ${line_count}"
    if grep -Fq "/" "${sums_path}"; then
        fail "SHA256SUMS.txt must reference basenames only (found '/'): $(cat "${sums_path}")"
    fi
    assert_file_contains "${sums_path}" "${dmg_name}"
    assert_file_contains "${sums_path}" "${zip_name}"
    (cd "${out_dir}" && shasum -a 256 -c SHA256SUMS.txt >/dev/null)

    hdiutil verify "${dmg_path}" >/dev/null

    mkdir -p "${mount_point}"
    hdiutil attach -nobrowse -readonly -mountpoint "${mount_point}" "${dmg_path}" >/dev/null
    MOUNTED_DMG_DIR="${mount_point}"

    [[ -d "${mount_point}/Quietslip.app" ]] || fail "Quietslip.app missing inside mounted DMG"
    codesign --verify --deep --strict "${mount_point}/Quietslip.app"

    [[ -L "${mount_point}/Applications" ]] || fail "Applications symlink missing inside mounted DMG"
    local link_target
    link_target="$(readlink "${mount_point}/Applications")"
    [[ "${link_target}" == "/Applications" ]] || fail "expected Applications symlink -> /Applications, got '${link_target}'"

    hdiutil detach "${mount_point}" >/dev/null
    MOUNTED_DMG_DIR=""

    mkdir -p "${unzip_dir}"
    ditto -x -k "${zip_path}" "${unzip_dir}"
    [[ -d "${unzip_dir}/Quietslip.app" ]] || fail "Quietslip.app missing after extracting ZIP"
    codesign --verify --deep --strict "${unzip_dir}/Quietslip.app"
}

test_ci_workflow_contract() {
    [[ -f "${CI_WORKFLOW}" ]] || fail "${CI_WORKFLOW} does not exist"

    ruby -ryaml -e '
      def assert_cond(cond, msg)
        abort("ASSERTION FAILED: #{msg}") unless cond
      end

      path = ARGV.fetch(0)
      data = YAML.safe_load(File.read(path), aliases: true)
      assert_cond(data.is_a?(Hash), "workflow root must be a mapping")
      assert_cond(data["name"] == "CI", "expected name == \"CI\", got #{data["name"].inspect}")

      triggers = data.key?("on") ? data["on"] : data[true]
      assert_cond(triggers.is_a?(Hash), "expected triggers (on) mapping")
      assert_cond(triggers.dig("push", "branches") == ["main"], "expected on.push.branches == [\"main\"], got #{triggers.dig("push", "branches").inspect}")
      assert_cond(triggers.dig("pull_request", "branches") == ["main"], "expected on.pull_request.branches == [\"main\"], got #{triggers.dig("pull_request", "branches").inspect}")
      assert_cond(triggers.key?("workflow_dispatch"), "expected on.workflow_dispatch trigger")

      assert_cond(data["permissions"] == { "contents" => "read" }, "expected permissions == {\"contents\" => \"read\"}, got #{data["permissions"].inspect}")

      concurrency = data["concurrency"]
      assert_cond(concurrency.is_a?(Hash), "expected concurrency mapping")
      group = concurrency["group"].to_s
      assert_cond(group.include?("github.workflow") && group.include?("github.ref"), "expected concurrency.group to reference github.workflow and github.ref, got #{group.inspect}")
      expected_cancel = "${{ github.event_name == \x27pull_request\x27 }}"
      assert_cond(concurrency["cancel-in-progress"] == expected_cancel, "expected concurrency.cancel-in-progress == #{expected_cancel.inspect}, got #{concurrency["cancel-in-progress"].inspect}")

      jobs = data["jobs"]
      assert_cond(jobs.is_a?(Hash), "expected jobs mapping")
      job = jobs["test-and-bundle"]
      assert_cond(job.is_a?(Hash), "expected job \"test-and-bundle\"")
      assert_cond(job["runs-on"] == "macos-15", "expected runs-on == \"macos-15\", got #{job["runs-on"].inspect}")
      assert_cond(job["timeout-minutes"] == 30, "expected timeout-minutes == 30, got #{job["timeout-minutes"].inspect}")

      steps = job["steps"]
      assert_cond(steps.is_a?(Array) && !steps.empty?, "expected non-empty steps array")

      allowed_actions = ["actions/checkout@v4", "actions/cache@v4"]
      steps.each_with_index do |step, idx|
        if step["uses"]
          assert_cond(allowed_actions.include?(step["uses"]), "disallowed action at step #{idx}: #{step["uses"].inspect}")
        end
        if step["run"]
          assert_cond(step["shell"] == "bash", "step #{idx} (#{step["name"].inspect}) must set shell: bash")
          assert_cond(step["run"].include?("set -euo pipefail"), "step #{idx} (#{step["name"].inspect}) run block must set -euo pipefail")
          IO.popen(["/bin/bash", "-n"], "w") { |io| io.write(step["run"]) }
          assert_cond($?.success?, "step #{idx} (#{step["name"].inspect}) failed /bin/bash -n syntax check")
        end
      end

      checkout_idx = steps.index { |s| s["uses"] == "actions/checkout@v4" }
      assert_cond(!checkout_idx.nil?, "expected actions/checkout@v4 step")

      toolchain_idx = steps.index { |s| s["id"] == "toolchain" }
      assert_cond(!toolchain_idx.nil?, "expected toolchain step with id: toolchain")
      toolchain_run = steps[toolchain_idx]["run"].to_s
      assert_cond(toolchain_run.include?("DEVELOPER_DIR=\"$(xcode-select -p)\""), "toolchain step must compute DEVELOPER_DIR=\"$(xcode-select -p)\"")
      assert_cond(toolchain_run.include?("GITHUB_ENV") && toolchain_run.include?("DEVELOPER_DIR="), "toolchain step must export DEVELOPER_DIR into GITHUB_ENV")
      assert_cond(toolchain_run.include?("xcodebuild -version"), "toolchain step must run xcodebuild -version")
      assert_cond(toolchain_run.include?("swift --version"), "toolchain step must run swift --version")
      assert_cond(toolchain_run.include?("shasum -a 256"), "toolchain step must compute SHA256 fingerprint")
      assert_cond(toolchain_run.include?("fingerprint=") && toolchain_run.include?("GITHUB_OUTPUT"), "toolchain step must write fingerprint to GITHUB_OUTPUT")

      cache_idx = steps.index { |s| s["uses"] == "actions/cache@v4" }
      assert_cond(!cache_idx.nil?, "expected actions/cache@v4 step")
      cache_with = steps[cache_idx]["with"]
      assert_cond(cache_with.is_a?(Hash), "expected cache step with mapping")
      assert_cond(cache_with["path"] == ".build", "expected cache path == \".build\", got #{cache_with["path"].inspect}")
      cache_key = cache_with["key"].to_s
      ["runner.os", "runner.arch", "steps.toolchain.outputs.fingerprint", "hashFiles(\x27Package.swift\x27)", "hashFiles(\x27Package.resolved\x27)"].each do |token|
        assert_cond(cache_key.include?(token), "expected cache key to include #{token}, got #{cache_key.inspect}")
      end
      restore_keys = cache_with["restore-keys"].to_s
      ["runner.os", "runner.arch", "steps.toolchain.outputs.fingerprint", "hashFiles(\x27Package.swift\x27)"].each do |token|
        assert_cond(restore_keys.include?(token), "expected cache restore-keys to include #{token}, got #{restore_keys.inspect}")
      end

      test_idx = steps.index { |s| s["run"].to_s.match?(/(^|\n)\s*swift test(\s|$)/) }
      assert_cond(!test_idx.nil?, "expected step running swift test")

      bundle_cmd = "BUILD_CONFIG=release CODESIGN_IDENTITY=\"-\" ./scripts/bundle-app.sh"
      codesign_cmd = "codesign --verify --deep --strict build/Quietslip.app"
      bundle_idx = steps.index { |s| s["run"].to_s.include?(bundle_cmd) }
      codesign_idx = steps.index { |s| s["run"].to_s.include?(codesign_cmd) }
      assert_cond(!bundle_idx.nil?, "expected step running #{bundle_cmd}")
      assert_cond(!codesign_idx.nil?, "expected step running #{codesign_cmd}")

      assert_cond(checkout_idx < toolchain_idx, "checkout step must precede toolchain step")
      assert_cond(toolchain_idx < cache_idx, "toolchain step must precede cache step")
      assert_cond(cache_idx < test_idx, "cache step must precede swift test step")
      assert_cond(toolchain_idx < test_idx, "toolchain step must precede swift test step")
      assert_cond(test_idx < bundle_idx, "swift test step must precede bundle step")
      if bundle_idx == codesign_idx
        run_text = steps[bundle_idx]["run"].to_s
        assert_cond(run_text.index(bundle_cmd) < run_text.index(codesign_cmd), "bundle-app.sh must run before codesign --verify")
      else
        assert_cond(bundle_idx < codesign_idx, "bundle step must precede codesign --verify step")
      end
    ' "${CI_WORKFLOW}"
}

test_release_workflow_contract() {
    [[ -f "${RELEASE_WORKFLOW}" ]] || fail "${RELEASE_WORKFLOW} does not exist"

    ruby -ryaml -e '
      def assert_cond(cond, msg)
        abort("ASSERTION FAILED: #{msg}") unless cond
      end

      path = ARGV.fetch(0)
      data = YAML.safe_load(File.read(path), aliases: true)
      assert_cond(data.is_a?(Hash), "workflow root must be a mapping")
      assert_cond(data["name"] == "Release", "expected name == \"Release\", got #{data["name"].inspect}")

      triggers = data.key?("on") ? data["on"] : data[true]
      assert_cond(triggers.is_a?(Hash), "expected triggers (on) mapping")
      assert_cond(triggers.dig("push", "tags") == ["v[0-9]*.[0-9]*.[0-9]*"], "expected on.push.tags == [\"v[0-9]*.[0-9]*.[0-9]*\"], got #{triggers.dig("push", "tags").inspect}")

      assert_cond(data["permissions"] == { "contents" => "write" }, "expected permissions == {\"contents\" => \"write\"}, got #{data["permissions"].inspect}")

      concurrency = data["concurrency"]
      assert_cond(concurrency.is_a?(Hash), "expected concurrency mapping")
      group = concurrency["group"].to_s
      assert_cond(group.include?("github.ref"), "expected concurrency.group to reference github.ref, got #{group.inspect}")
      assert_cond(concurrency["cancel-in-progress"] == false, "expected concurrency.cancel-in-progress == false, got #{concurrency["cancel-in-progress"].inspect}")

      jobs = data["jobs"]
      assert_cond(jobs.is_a?(Hash), "expected jobs mapping")
      job = jobs["release"]
      assert_cond(job.is_a?(Hash), "expected job \"release\"")
      assert_cond(job["runs-on"] == "macos-15", "expected runs-on == \"macos-15\", got #{job["runs-on"].inspect}")
      assert_cond(job["timeout-minutes"] == 40, "expected timeout-minutes == 40, got #{job["timeout-minutes"].inspect}")

      steps = job["steps"]
      assert_cond(steps.is_a?(Array) && !steps.empty?, "expected non-empty steps array")

      allowed_actions = ["actions/checkout@v4", "actions/cache@v4"]
      steps.each_with_index do |step, idx|
        if step["uses"]
          assert_cond(allowed_actions.include?(step["uses"]), "disallowed action at step #{idx}: #{step["uses"].inspect}")
        end
        if step["run"]
          assert_cond(step["shell"] == "bash", "step #{idx} (#{step["name"].inspect}) must set shell: bash")
          assert_cond(step["run"].include?("set -euo pipefail"), "step #{idx} (#{step["name"].inspect}) run block must set -euo pipefail")
          IO.popen(["/bin/bash", "-n"], "w") { |io| io.write(step["run"]) }
          assert_cond($?.success?, "step #{idx} (#{step["name"].inspect}) failed /bin/bash -n syntax check")
        end
      end

      checkout_idx = steps.index { |s| s["uses"] == "actions/checkout@v4" }
      assert_cond(!checkout_idx.nil?, "expected actions/checkout@v4 step")
      assert_cond(steps[checkout_idx].dig("with", "fetch-depth") == 0, "expected checkout with.fetch-depth == 0, got #{steps[checkout_idx].dig("with", "fetch-depth").inspect}")

      verify_tag_cmd = "./scripts/package-release.sh --tag \"${GITHUB_REF_NAME}\" --verify-tag-only"
      verify_tag_idx = steps.index { |s| s["run"].to_s.include?(verify_tag_cmd) }
      assert_cond(!verify_tag_idx.nil?, "expected fail-fast step running #{verify_tag_cmd}")

      toolchain_idx = steps.index { |s| s["id"] == "toolchain" }
      assert_cond(!toolchain_idx.nil?, "expected toolchain step with id: toolchain")
      toolchain_run = steps[toolchain_idx]["run"].to_s
      assert_cond(toolchain_run.include?("DEVELOPER_DIR=\"$(xcode-select -p)\""), "toolchain step must compute DEVELOPER_DIR=\"$(xcode-select -p)\"")
      assert_cond(toolchain_run.include?("GITHUB_ENV") && toolchain_run.include?("DEVELOPER_DIR="), "toolchain step must export DEVELOPER_DIR into GITHUB_ENV")
      assert_cond(toolchain_run.include?("xcodebuild -version"), "toolchain step must run xcodebuild -version")
      assert_cond(toolchain_run.include?("swift --version"), "toolchain step must run swift --version")
      assert_cond(toolchain_run.include?("shasum -a 256"), "toolchain step must compute SHA256 fingerprint")
      assert_cond(toolchain_run.include?("fingerprint=") && toolchain_run.include?("GITHUB_OUTPUT"), "toolchain step must write fingerprint to GITHUB_OUTPUT")

      cache_idx = steps.index { |s| s["uses"] == "actions/cache@v4" }
      assert_cond(!cache_idx.nil?, "expected actions/cache@v4 step")
      cache_with = steps[cache_idx]["with"]
      assert_cond(cache_with.is_a?(Hash), "expected cache step with mapping")
      assert_cond(cache_with["path"] == ".build", "expected cache path == \".build\", got #{cache_with["path"].inspect}")
      cache_key = cache_with["key"].to_s
      ["runner.os", "runner.arch", "steps.toolchain.outputs.fingerprint", "hashFiles(\x27Package.swift\x27)", "hashFiles(\x27Package.resolved\x27)"].each do |token|
        assert_cond(cache_key.include?(token), "expected cache key to include #{token}, got #{cache_key.inspect}")
      end
      restore_keys = cache_with["restore-keys"].to_s
      ["runner.os", "runner.arch", "steps.toolchain.outputs.fingerprint", "hashFiles(\x27Package.swift\x27)"].each do |token|
        assert_cond(restore_keys.include?(token), "expected cache restore-keys to include #{token}, got #{restore_keys.inspect}")
      end

      test_idx = steps.index { |s| s["run"].to_s.match?(/(^|\n)\s*swift test(\s|$)/) }
      assert_cond(!test_idx.nil?, "expected step running swift test")

      package_cmd = "./scripts/package-release.sh --tag \"${GITHUB_REF_NAME}\" --output-dir build/release"
      package_idx = steps.index { |s| s["run"].to_s.include?(package_cmd) }
      assert_cond(!package_idx.nil?, "expected step running #{package_cmd}")

      publish_idx = steps.index { |s| s["id"] == "publish-release" }
      assert_cond(!publish_idx.nil?, "expected publish step with id: publish-release")
      publish_step = steps[publish_idx]
      assert_cond(publish_step["shell"] == "bash", "publish-release step must set shell: bash")
      assert_cond(publish_step.dig("env", "GH_TOKEN") == "${{ secrets.GITHUB_TOKEN }}", "publish-release step must set env.GH_TOKEN == \"${{ secrets.GITHUB_TOKEN }}\", got #{publish_step.dig("env", "GH_TOKEN").inspect}")

      assert_cond(checkout_idx < verify_tag_idx, "checkout step must precede tag verification step")
      assert_cond(verify_tag_idx < test_idx, "tag verification step must precede swift test step")
      assert_cond(checkout_idx < toolchain_idx, "checkout step must precede toolchain step")
      assert_cond(toolchain_idx < cache_idx, "toolchain step must precede cache step")
      assert_cond(cache_idx < test_idx, "cache step must precede swift test step")
      assert_cond(toolchain_idx < test_idx, "toolchain step must precede swift test step")
      assert_cond(test_idx < package_idx, "swift test step must precede package-release.sh step")
      assert_cond(package_idx < publish_idx, "package-release.sh step must precede publish-release step")
    ' "${RELEASE_WORKFLOW}"
}

test_release_publish_step_behavior_with_mock_gh() {
    [[ -f "${RELEASE_WORKFLOW}" ]] || fail "${RELEASE_WORKFLOW} does not exist"

    local publish_script="${TMP_ROOT}/publish-release-step.sh"
    local mock_bin="${TMP_ROOT}/mock-bin"
    mkdir -p "${mock_bin}"

    ruby -ryaml -e '
      data = YAML.safe_load(File.read(ARGV.fetch(0)), aliases: true)
      steps = data.dig("jobs", "release", "steps") || []
      step = steps.find { |s| s["id"] == "publish-release" }
      abort("publish-release step not found in release.yml") unless step && step["run"]
      File.write(ARGV.fetch(1), step["run"])
    ' "${RELEASE_WORKFLOW}" "${publish_script}"

    cat > "${mock_bin}/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

if [[ -n "${MOCK_GH_LOG:-}" ]]; then
    printf 'CALL' >> "${MOCK_GH_LOG}"
    for arg in "$@"; do
        printf '\t%s' "${arg}" >> "${MOCK_GH_LOG}"
    done
    printf '\n' >> "${MOCK_GH_LOG}"
fi

if [[ "${1:-}" == "release" && "${2:-}" == "view" ]]; then
    if [[ -n "${MOCK_GH_VIEW_STDOUT:-}" ]]; then
        printf '%s\n' "${MOCK_GH_VIEW_STDOUT}"
    fi
    if [[ -n "${MOCK_GH_VIEW_STDERR:-}" ]]; then
        printf '%s\n' "${MOCK_GH_VIEW_STDERR}" >&2
    fi
    exit "${MOCK_GH_VIEW_EXIT:-0}"
fi

if [[ "${1:-}" == "release" && "${2:-}" == "create" ]]; then
    shift 2
    while [[ $# -gt 0 ]]; do
        if [[ "$1" == "--notes-file" && $# -ge 2 ]]; then
            if [[ -n "${MOCK_GH_CAPTURED_NOTES:-}" && -f "$2" ]]; then
                cp "$2" "${MOCK_GH_CAPTURED_NOTES}"
            fi
            shift 2
        else
            shift
        fi
    done
    exit 0
fi

if [[ "${1:-}" == "release" && "${2:-}" == "upload" ]]; then
    exit 0
fi

echo "Unexpected mock gh invocation: $*" >&2
exit 99
EOF
    chmod +x "${mock_bin}/gh"

    prepare_case_workdir() {
        local case_dir="$1"
        local tag="$2"
        mkdir -p "${case_dir}/build/release"
        printf 'dummy-dmg\n' > "${case_dir}/build/release/Quietslip-${tag}-macos-arm64.dmg"
        printf 'dummy-zip\n' > "${case_dir}/build/release/Quietslip-${tag}-macos-arm64.zip"
        printf 'dummy-sums\n' > "${case_dir}/build/release/SHA256SUMS.txt"
    }

    # Case A: New stable tag (v1.21.1), gh release view exits 1 with "release not found"
    local case_a="${TMP_ROOT}/publish-case-a"
    local case_a_log="${case_a}/gh.log"
    local case_a_notes="${case_a}/captured-notes.md"
    local case_a_err="${case_a}/stderr.log"
    prepare_case_workdir "${case_a}" "v1.21.1"
    (
        cd "${case_a}"
        PATH="${mock_bin}:${PATH}" \
        GITHUB_REF_NAME="v1.21.1" \
        GH_TOKEN="mock-token" \
        MOCK_GH_LOG="${case_a_log}" \
        MOCK_GH_CAPTURED_NOTES="${case_a_notes}" \
        MOCK_GH_VIEW_EXIT=1 \
        MOCK_GH_VIEW_STDOUT="" \
        MOCK_GH_VIEW_STDERR="release not found" \
        /bin/bash -euo pipefail "${publish_script}" >/dev/null 2>"${case_a_err}"
    )
    [[ -f "${case_a_notes}" ]] || fail "Case A: expected --notes-file to be passed and readable"
    assert_file_contains "${case_a_notes}" "macOS 14.0"
    assert_file_contains "${case_a_notes}" "Apple Silicon"
    assert_file_contains "${case_a_notes}" ".dmg"
    assert_file_contains "${case_a_notes}" "Applications"
    assert_file_contains "${case_a_notes}" ".zip"
    assert_file_contains "${case_a_notes}" "xattr -cr /Applications/Quietslip.app"
    assert_file_contains "${case_a_notes}" "shasum -a 256 -c SHA256SUMS.txt"
    ruby -e '
      calls = File.readlines(ARGV.fetch(0), chomp: true).map { |l| l.split("\t")[1..] }
      abort("Case A: expected 2 gh calls, got #{calls.inspect}") unless calls.length == 2
      abort("Case A: unexpected view call: #{calls[0].inspect}") unless calls[0] == ["release", "view", "v1.21.1", "--json", "isDraft", "--jq", ".isDraft"]
      create = calls.find { |c| c[0, 2] == ["release", "create"] }
      abort("Case A: missing gh release create call: #{calls.inspect}") unless create
      abort("Case A: unexpected gh release upload call: #{calls.inspect}") if calls.any? { |c| c[0, 2] == ["release", "upload"] }
      abort("Case A: expected tag v1.21.1, got #{create.inspect}") unless create[2] == "v1.21.1"
      expected_assets = [
        "build/release/Quietslip-v1.21.1-macos-arm64.dmg",
        "build/release/Quietslip-v1.21.1-macos-arm64.zip",
        "build/release/SHA256SUMS.txt"
      ]
      expected_assets.each do |asset|
        abort("Case A: missing asset #{asset} in #{create.inspect}") unless create.include?(asset)
      end
      abort("Case A: missing --draft in #{create.inspect}") unless create.include?("--draft")
      abort("Case A: missing --generate-notes in #{create.inspect}") unless create.include?("--generate-notes")
      title_idx = create.index("--title")
      abort("Case A: expected --title v1.21.1 in #{create.inspect}") unless title_idx && create[title_idx + 1] == "v1.21.1"
      notes_idx = create.index("--notes-file")
      abort("Case A: expected --notes-file <path> in #{create.inspect}") unless notes_idx && !create[notes_idx + 1].to_s.empty?
      abort("Case A: stable tag must not pass --prerelease: #{create.inspect}") if create.include?("--prerelease")
    ' "${case_a_log}"

    # Case B: New prerelease tag (v1.22.0-beta.1), gh release view exits 1 with "Release not found"
    local case_b="${TMP_ROOT}/publish-case-b"
    local case_b_log="${case_b}/gh.log"
    local case_b_notes="${case_b}/captured-notes.md"
    local case_b_err="${case_b}/stderr.log"
    prepare_case_workdir "${case_b}" "v1.22.0-beta.1"
    (
        cd "${case_b}"
        PATH="${mock_bin}:${PATH}" \
        GITHUB_REF_NAME="v1.22.0-beta.1" \
        GH_TOKEN="mock-token" \
        MOCK_GH_LOG="${case_b_log}" \
        MOCK_GH_CAPTURED_NOTES="${case_b_notes}" \
        MOCK_GH_VIEW_EXIT=1 \
        MOCK_GH_VIEW_STDOUT="" \
        MOCK_GH_VIEW_STDERR="Release not found" \
        /bin/bash -euo pipefail "${publish_script}" >/dev/null 2>"${case_b_err}"
    )
    ruby -e '
      calls = File.readlines(ARGV.fetch(0), chomp: true).map { |l| l.split("\t")[1..] }
      abort("Case B: expected 2 gh calls, got #{calls.inspect}") unless calls.length == 2
      create = calls.find { |c| c[0, 2] == ["release", "create"] }
      abort("Case B: missing gh release create call: #{calls.inspect}") unless create
      abort("Case B: unexpected gh release upload call: #{calls.inspect}") if calls.any? { |c| c[0, 2] == ["release", "upload"] }
      abort("Case B: expected tag v1.22.0-beta.1, got #{create.inspect}") unless create[2] == "v1.22.0-beta.1"
      expected_assets = [
        "build/release/Quietslip-v1.22.0-beta.1-macos-arm64.dmg",
        "build/release/Quietslip-v1.22.0-beta.1-macos-arm64.zip",
        "build/release/SHA256SUMS.txt"
      ]
      expected_assets.each do |asset|
        abort("Case B: missing asset #{asset} in #{create.inspect}") unless create.include?(asset)
      end
      abort("Case B: missing --draft in #{create.inspect}") unless create.include?("--draft")
      abort("Case B: missing --prerelease in #{create.inspect}") unless create.include?("--prerelease")
      abort("Case B: missing --generate-notes in #{create.inspect}") unless create.include?("--generate-notes")
      title_idx = create.index("--title")
      abort("Case B: expected --title v1.22.0-beta.1 in #{create.inspect}") unless title_idx && create[title_idx + 1] == "v1.22.0-beta.1"
      notes_idx = create.index("--notes-file")
      abort("Case B: expected --notes-file <path> in #{create.inspect}") unless notes_idx && !create[notes_idx + 1].to_s.empty?
    ' "${case_b_log}"

    # Case C: Existing Draft release, gh release view exits 0 with "true"
    local case_c="${TMP_ROOT}/publish-case-c"
    local case_c_log="${case_c}/gh.log"
    local case_c_err="${case_c}/stderr.log"
    prepare_case_workdir "${case_c}" "v1.21.1"
    (
        cd "${case_c}"
        PATH="${mock_bin}:${PATH}" \
        GITHUB_REF_NAME="v1.21.1" \
        GH_TOKEN="mock-token" \
        MOCK_GH_LOG="${case_c_log}" \
        MOCK_GH_VIEW_EXIT=0 \
        MOCK_GH_VIEW_STDOUT="true" \
        MOCK_GH_VIEW_STDERR="" \
        /bin/bash -euo pipefail "${publish_script}" >/dev/null 2>"${case_c_err}"
    )
    ruby -e '
      calls = File.readlines(ARGV.fetch(0), chomp: true).map { |l| l.split("\t")[1..] }
      abort("Case C: expected 2 gh calls, got #{calls.inspect}") unless calls.length == 2
      upload = calls.find { |c| c[0, 2] == ["release", "upload"] }
      abort("Case C: missing gh release upload call: #{calls.inspect}") unless upload
      abort("Case C: must not invoke gh release create: #{calls.inspect}") if calls.any? { |c| c[0, 2] == ["release", "create"] }
      abort("Case C: expected tag v1.21.1, got #{upload.inspect}") unless upload[2] == "v1.21.1"
      abort("Case C: missing --clobber in #{upload.inspect}") unless upload.include?("--clobber")
      expected_assets = [
        "build/release/Quietslip-v1.21.1-macos-arm64.dmg",
        "build/release/Quietslip-v1.21.1-macos-arm64.zip",
        "build/release/SHA256SUMS.txt"
      ]
      expected_assets.each do |asset|
        abort("Case C: missing asset #{asset} in #{upload.inspect}") unless upload.include?(asset)
      end
    ' "${case_c_log}"

    # Case D: Existing Published release, gh release view exits 0 with "false"
    local case_d="${TMP_ROOT}/publish-case-d"
    local case_d_log="${case_d}/gh.log"
    local case_d_err="${case_d}/stderr.log"
    local case_d_rc=0
    prepare_case_workdir "${case_d}" "v1.21.1"
    set +e
    (
        cd "${case_d}"
        PATH="${mock_bin}:${PATH}" \
        GITHUB_REF_NAME="v1.21.1" \
        GH_TOKEN="mock-token" \
        MOCK_GH_LOG="${case_d_log}" \
        MOCK_GH_VIEW_EXIT=0 \
        MOCK_GH_VIEW_STDOUT="false" \
        MOCK_GH_VIEW_STDERR="" \
        /bin/bash -euo pipefail "${publish_script}" >/dev/null 2>"${case_d_err}"
    )
    case_d_rc=$?
    set -e
    if [[ "${case_d_rc}" -eq 0 ]]; then
        fail "Case D: expected non-zero exit for already published release"
    fi
    if ! grep -qi "already published" "${case_d_err}"; then
        fail "Case D: expected stderr to mention already published, got: $(cat "${case_d_err}")"
    fi
    ruby -e '
      calls = File.readlines(ARGV.fetch(0), chomp: true).map { |l| l.split("\t")[1..] }
      abort("Case D: expected only 1 gh call (view), got #{calls.inspect}") unless calls.length == 1 && calls[0][0, 2] == ["release", "view"]
    ' "${case_d_log}"

    # Case E: Unexpected gh auth/network error, gh release view exits 1 with "HTTP 502 Bad Gateway"
    local case_e="${TMP_ROOT}/publish-case-e"
    local case_e_log="${case_e}/gh.log"
    local case_e_err="${case_e}/stderr.log"
    local case_e_rc=0
    prepare_case_workdir "${case_e}" "v1.21.1"
    set +e
    (
        cd "${case_e}"
        PATH="${mock_bin}:${PATH}" \
        GITHUB_REF_NAME="v1.21.1" \
        GH_TOKEN="mock-token" \
        MOCK_GH_LOG="${case_e_log}" \
        MOCK_GH_VIEW_EXIT=1 \
        MOCK_GH_VIEW_STDOUT="" \
        MOCK_GH_VIEW_STDERR="HTTP 502 Bad Gateway" \
        /bin/bash -euo pipefail "${publish_script}" >/dev/null 2>"${case_e_err}"
    )
    case_e_rc=$?
    set -e
    if [[ "${case_e_rc}" -eq 0 ]]; then
        fail "Case E: expected non-zero exit for unexpected gh error"
    fi
    assert_file_contains "${case_e_err}" "HTTP 502 Bad Gateway"
    ruby -e '
      calls = File.readlines(ARGV.fetch(0), chomp: true).map { |l| l.split("\t")[1..] }
      abort("Case E: expected only 1 gh call (view), got #{calls.inspect}") unless calls.length == 1 && calls[0][0, 2] == ["release", "view"]
    ' "${case_e_log}"
}

run_test test_package_script_syntax
run_test test_verify_tag_matches_info_plist
run_test test_verify_tag_rejects_mismatch_and_invalid_formats
run_test test_package_rejects_missing_app_and_non_arm64_binary
run_test test_package_creates_verified_dmg_zip_and_checksums_preserving_unrelated_files
run_test test_ci_workflow_contract
run_test test_release_workflow_contract
run_test test_release_publish_step_behavior_with_mock_gh

echo "All ${TESTS_RUN} release workflow tests passed."
