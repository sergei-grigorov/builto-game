#!/usr/bin/env bash
# Ставит закреплённую версию Godot и шаблоны для Android, сверяя контрольные суммы.
# Использование: install_godot.sh <папка для godot>
set -euo pipefail

readonly VERSION="4.7.2"
readonly EDITOR_SHA512="9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65"
readonly TEMPLATES_SHA512="ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079"
readonly BASE_URL="https://github.com/godotengine/godot/releases/download/${VERSION}-stable"

target_dir="${1:?нужна папка для godot}"
templates_dir="${HOME}/.local/share/godot/export_templates/${VERSION}.stable"

if [[ ! -x "${target_dir}/godot" || ! -f "${templates_dir}/android_debug.apk" ]]; then
    work_dir="$(mktemp -d)"
    trap 'rm -rf "${work_dir}"' EXIT

    curl -fsSL --retry 3 -o "${work_dir}/editor.zip" "${BASE_URL}/Godot_v${VERSION}-stable_linux.x86_64.zip"
    curl -fsSL --retry 3 -o "${work_dir}/templates.tpz" "${BASE_URL}/Godot_v${VERSION}-stable_export_templates.tpz"
    sha512sum --check --quiet - <<EOF
${EDITOR_SHA512}  ${work_dir}/editor.zip
${TEMPLATES_SHA512}  ${work_dir}/templates.tpz
EOF

    mkdir -p "${target_dir}" "${templates_dir}"
    unzip -q -o "${work_dir}/editor.zip" -d "${work_dir}"
    install -m 755 "${work_dir}/Godot_v${VERSION}-stable_linux.x86_64" "${target_dir}/godot"
    unzip -q -o -j "${work_dir}/templates.tpz" \
        templates/version.txt templates/android_debug.apk templates/android_release.apk \
        -d "${templates_dir}"
fi

# Godot берёт пути к Java и Android SDK только из настроек редактора.
settings_dir="${HOME}/.config/godot"
mkdir -p "${settings_dir}"
cat > "${settings_dir}/editor_settings-${VERSION%.*}.tres" <<EOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "${JAVA_HOME:?}"
export/android/android_sdk_path = "${ANDROID_HOME:?}"
EOF

"${target_dir}/godot" --version
