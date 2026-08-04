#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_dir="$(cd -- "${script_dir}/.." && pwd)"
core_dir="${repo_dir}/core"
shell_dir="${repo_dir}/quickshell"
binary="${core_dir}/bin/dms"
wrapper="${core_dir}/bin/dms-dev"

if [[ ! -f "${shell_dir}/shell.qml" ]]; then
    printf 'error: shell.qml not found in %s\n' "${shell_dir}" >&2
    exit 1
fi

if [[ ! -e "${shell_dir}/DankCommon/Widgets/DankIcon.qml" ]]; then
    printf 'Initializing DankCommon submodule...\n'
    git -C "${repo_dir}" submodule update --init dank-qml-common
fi

printf 'Building dms from %s...\n' "${core_dir}"
make -C "${core_dir}" build

if [[ ! -x "${binary}" ]]; then
    printf 'error: build did not create %s\n' "${binary}" >&2
    exit 1
fi

cat >"${wrapper}" <<EOF
#!/usr/bin/env bash
exec "${binary}" -c "${shell_dir}" "\$@"
EOF
chmod +x "${wrapper}"

printf '\nReady: %s\n' "${wrapper}"
printf 'Shell: %s\n' "${shell_dir}"
printf '\nExamples:\n'
printf '  %s run\n' "${wrapper}"
printf '  %s restart\n' "${wrapper}"
printf '  %s ipc call dash toggle wallpaper\n' "${wrapper}"
