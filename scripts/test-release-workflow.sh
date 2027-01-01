#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGE_SCRIPT="${ROOT_DIR}/scripts/package-release.sh"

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
    <string>JustHighlightsApp</string>
    <key>CFBundleIdentifier</key>
    <string>com.justhighlights.test</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>JustHighlights</string>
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
    clang -arch "${arch}" "${src_file}" -o "${app_dir}/Contents/MacOS/JustHighlightsApp"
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
    local x86_app="${TMP_ROOT}/x86/JustHighlights.app"

    write_test_info_plist "${plist}" "1.21.1"

    expect_failure "${err_file}" "${PACKAGE_SCRIPT}" \
        --tag v1.21.1 \
        --info-plist "${plist}" \
        --skip-build \
        --app-bundle "${TMP_ROOT}/does-not-exist/JustHighlights.app" \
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
    local arm64_app="${TMP_ROOT}/arm64/JustHighlights.app"
    local out_dir="${TMP_ROOT}/release output dir"
    local sentinel="${out_dir}/keep-me.txt"
    local dmg_name="JustHighlights-v1.21.1-macos-arm64.dmg"
    local zip_name="JustHighlights-v1.21.1-macos-arm64.zip"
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

    [[ -d "${mount_point}/JustHighlights.app" ]] || fail "JustHighlights.app missing inside mounted DMG"
    codesign --verify --deep --strict "${mount_point}/JustHighlights.app"

    [[ -L "${mount_point}/Applications" ]] || fail "Applications symlink missing inside mounted DMG"
    local link_target
    link_target="$(readlink "${mount_point}/Applications")"
    [[ "${link_target}" == "/Applications" ]] || fail "expected Applications symlink -> /Applications, got '${link_target}'"

    hdiutil detach "${mount_point}" >/dev/null
    MOUNTED_DMG_DIR=""

    mkdir -p "${unzip_dir}"
    ditto -x -k "${zip_path}" "${unzip_dir}"
    [[ -d "${unzip_dir}/JustHighlights.app" ]] || fail "JustHighlights.app missing after extracting ZIP"
    codesign --verify --deep --strict "${unzip_dir}/JustHighlights.app"
}

run_test test_package_script_syntax
run_test test_verify_tag_matches_info_plist
run_test test_verify_tag_rejects_mismatch_and_invalid_formats
run_test test_package_rejects_missing_app_and_non_arm64_binary
run_test test_package_creates_verified_dmg_zip_and_checksums_preserving_unrelated_files

echo "All ${TESTS_RUN} release workflow tests passed."
