set shell := ["bash", "-eu", "-o", "pipefail", "-c"]

xcode_developer_dir := "/Applications/Xcode.app/Contents/Developer"
dev_app_name := "OmniWM Dev"
dev_bundle_id := "com.barut.OmniWM.dev"
ghostty_release_tag := "v0.5.9"
ghostty_bundle_asset := "GhosttyKit.xcframework-" + ghostty_release_tag + ".zip"
ghostty_bundle_url := "https://github.com/BarutSRB/OmniWM/releases/download/" + ghostty_release_tag + "/" + ghostty_bundle_asset
ghostty_bundle_sha256 := "4e0e56b71489c6605bf8971dddcc873e2b1841a61fbd619f2e0b0a44b7904335"

_default:
    @just --list

# Download and verify the pinned GhosttyKit bundle required by SwiftPM.
get-libghostty:
    @if ./Scripts/ghostty-preflight.sh verify >/dev/null 2>&1; then \
        echo "GhosttyKit is already installed and verified"; \
        exit 0; \
    fi; \
    tmp_dir="$(mktemp -d)"; \
    trap 'rm -rf "$tmp_dir"' EXIT; \
    archive="$tmp_dir/{{ghostty_bundle_asset}}"; \
    echo "Downloading GhosttyKit {{ghostty_release_tag}}..."; \
    curl --fail --location --silent --show-error --output "$archive" "{{ghostty_bundle_url}}"; \
    archive_sha="$(shasum -a 256 "$archive" | awk '{print $1}')"; \
    if [[ "$archive_sha" != "{{ghostty_bundle_sha256}}" ]]; then \
        echo "error: GhosttyKit archive digest mismatch" >&2; \
        echo "expected: {{ghostty_bundle_sha256}}" >&2; \
        echo "actual:   $archive_sha" >&2; \
        exit 1; \
    fi; \
    mkdir "$tmp_dir/extracted"; \
    unzip -q "$archive" -d "$tmp_dir/extracted"; \
    relative_archive_path="$(awk -F= '$1 == "OMNIWM_GHOSTTY_ARCHIVE_RELATIVE_PATH" { print $2 }' Scripts/build-metadata.env)"; \
    expected_inner_sha="$(awk -F= '$1 == "OMNIWM_GHOSTTY_ARCHIVE_SHA256" { print $2 }' Scripts/build-metadata.env)"; \
    inner_archive="$tmp_dir/extracted/${relative_archive_path#Frameworks/}"; \
    if [[ -z "$relative_archive_path" || -z "$expected_inner_sha" || ! -f "$inner_archive" ]]; then \
        echo "error: downloaded GhosttyKit bundle is missing the expected archive" >&2; \
        exit 1; \
    fi; \
    inner_sha="$(shasum -a 256 "$inner_archive" | awk '{print $1}')"; \
    inner_archs="$(lipo "$inner_archive" -archs)"; \
    if [[ "$inner_sha" != "$expected_inner_sha" || "$inner_archs" != "arm64" ]]; then \
        echo "error: downloaded GhosttyKit inner archive failed verification" >&2; \
        echo "expected SHA-256: $expected_inner_sha" >&2; \
        echo "actual SHA-256:   $inner_sha" >&2; \
        echo "architectures:    $inner_archs" >&2; \
        exit 1; \
    fi; \
    mkdir -p Frameworks; \
    rm -rf Frameworks/GhosttyKit.xcframework; \
    mv "$tmp_dir/extracted/GhosttyKit.xcframework" Frameworks/GhosttyKit.xcframework; \
    ./Scripts/ghostty-preflight.sh verify; \
    echo "Installed verified GhosttyKit at Frameworks/GhosttyKit.xcframework"

build:
    ./Scripts/ghostty-preflight.sh verify
    ghostty_library_dir="$(./Scripts/ghostty-preflight.sh print-library-dir)"; \
    DEVELOPER_DIR="{{xcode_developer_dir}}" \
    LIBRARY_PATH="$ghostty_library_dir${LIBRARY_PATH:+:$LIBRARY_PATH}" \
    swiftly run swift build --arch arm64

install: build
    ghostty_library_dir="$(./Scripts/ghostty-preflight.sh print-library-dir)"; \
    build_dir="$(DEVELOPER_DIR="{{xcode_developer_dir}}" LIBRARY_PATH="$ghostty_library_dir${LIBRARY_PATH:+:$LIBRARY_PATH}" swiftly run swift build --arch arm64 --show-bin-path)"; \
    if ! identity_output="$(security find-identity -v -p codesigning)"; then \
        echo "error: failed to query codesigning identities" >&2; \
        exit 1; \
    fi; \
    requested_identity="${OMNIWM_CODESIGN_IDENTITY:-}"; \
    requested_matches=0; \
    apple_development_count=0; \
    identity=""; \
    identity_name=""; \
    while IFS= read -r line; do \
        if [[ "$line" =~ ^[[:space:]]*[0-9]+\)[[:space:]]+([[:xdigit:]]{40})[[:space:]]+\"(.*)\"$ ]]; then \
            candidate_hash="${BASH_REMATCH[1]}"; \
            candidate_name="${BASH_REMATCH[2]}"; \
            if [[ "$candidate_name" == "Apple Development:"* ]]; then \
                ((apple_development_count += 1)); \
                apple_development_hash="$candidate_hash"; \
                apple_development_name="$candidate_name"; \
            fi; \
            if [[ -n "$requested_identity" && ("$requested_identity" == "$candidate_hash" || "$requested_identity" == "$candidate_name") ]]; then \
                ((requested_matches += 1)); \
                identity="$candidate_hash"; \
                identity_name="$candidate_name"; \
            fi; \
        fi; \
    done <<< "$identity_output"; \
    if [[ -n "$requested_identity" && "$requested_matches" != 1 ]]; then \
        echo "error: requested codesigning identity matched $requested_matches valid identities: $requested_identity" >&2; \
        printf '%s\n' "$identity_output" >&2; \
        exit 1; \
    fi; \
    if [[ -z "$requested_identity" ]]; then \
        if [[ "$apple_development_count" != 1 ]]; then \
            echo "error: expected exactly one Apple Development codesigning identity; found $apple_development_count" >&2; \
            echo "Set OMNIWM_CODESIGN_IDENTITY to an exact identity name or SHA-1 hash." >&2; \
            printf '%s\n' "$identity_output" >&2; \
            exit 1; \
        fi; \
        identity="$apple_development_hash"; \
        identity_name="$apple_development_name"; \
    fi; \
    echo "Signing with: $identity_name ($identity)"; \
    app_name="${OMNIWM_DEV_APP_NAME:-{{dev_app_name}}}"; \
    bundle_id="${OMNIWM_DEV_BUNDLE_ID:-{{dev_bundle_id}}}"; \
    app_dir="$HOME/Applications/$app_name.app"; \
    rm -rf "$app_dir"; \
    mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"; \
    cp "$build_dir/OmniWM" "$app_dir/Contents/MacOS/OmniWM"; \
    cp "$build_dir/omniwmctl" "$app_dir/Contents/MacOS/omniwmctl"; \
    cp Info.plist "$app_dir/Contents/Info.plist"; \
    if command -v plutil >/dev/null 2>&1; then \
        plutil -replace CFBundleIdentifier -string "$bundle_id" "$app_dir/Contents/Info.plist"; \
        plutil -replace CFBundleDisplayName -string "$app_name" "$app_dir/Contents/Info.plist"; \
        plutil -replace CFBundleName -string "$app_name" "$app_dir/Contents/Info.plist"; \
        plutil -replace OMNIWMGitHash -string "$(git rev-parse --short HEAD 2>/dev/null || echo SNAPSHOT)" "$app_dir/Contents/Info.plist"; \
        plutil -lint "$app_dir/Contents/Info.plist" >/dev/null; \
    fi; \
    cp Resources/AppIcon.icns "$app_dir/Contents/Resources/AppIcon.icns"; \
    cp -R "$build_dir/OmniWM_OmniWM.bundle" "$app_dir/Contents/Resources/"; \
    codesign --force --options runtime --timestamp=none --sign "$identity" "$app_dir/Contents/MacOS/omniwmctl"; \
    codesign --force --options runtime --timestamp=none --entitlements OmniWM.entitlements --sign "$identity" "$app_dir/Contents/MacOS/OmniWM"; \
    codesign --force --options runtime --timestamp=none --entitlements OmniWM.entitlements --sign "$identity" "$app_dir"; \
    codesign --verify --verbose "$app_dir"; \
    echo "Installed signed app at $app_dir"
