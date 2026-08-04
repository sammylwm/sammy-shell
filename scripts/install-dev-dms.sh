#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_dir="$(cd -- "${script_dir}/.." && pwd)"
shell_dir="${repo_dir}/quickshell"
binary="${repo_dir}/core/bin/dms"
install_prefix="/usr/local"
installed_binary="${install_prefix}/bin/dms"
installed_shell="${install_prefix}/share/quickshell/dms"
systemd_dropin_dir="${HOME}/.config/systemd/user/dms.service.d"
systemd_dropin="${systemd_dropin_dir}/repository.conf"

for command_name in git go make sudo; do
    if ! command -v "${command_name}" >/dev/null 2>&1; then
        printf 'error: required command not found: %s\n' "${command_name}" >&2
        exit 1
    fi
done

# Ask for administrator authorization up front, before the potentially long build.
sudo -v

"${script_dir}/dev-dms-build.sh"

if [[ -e "${installed_shell}" && ! -L "${installed_shell}" ]]; then
    printf 'error: %s exists and is not a symbolic link\n' "${installed_shell}" >&2
    printf 'Move or remove it manually, then run this installer again.\n' >&2
    exit 1
fi

printf '\nInstalling the repository build under %s...\n' "${install_prefix}"
sudo install -D -m 755 "${binary}" "${installed_binary}"
sudo install -d "$(dirname -- "${installed_shell}")"
sudo ln -sfn "${shell_dir}" "${installed_shell}"

# Install the same desktop integration as a regular DMS installation.
sudo make -C "${repo_dir}" PREFIX="${install_prefix}" \
    install-completions install-icon install-desktop
make -C "${repo_dir}" PREFIX="${install_prefix}" install-systemd

# The development binary contains an embedded UI. Force the user service to
# prefer the live repository tree, so QML edits take effect after a restart.
mkdir -p "${systemd_dropin_dir}"
printf '[Service]\nEnvironment="DMS_SHELL_DIR=%s"\n' "${shell_dir}" >"${systemd_dropin}"
systemctl --user daemon-reload

printf '\nInstalled development DMS:\n'
printf '  binary: %s\n' "${installed_binary}"
printf '  shell:  %s -> %s\n' "${installed_shell}" "${shell_dir}"
printf '  systemd override: %s\n' "${systemd_dropin}"
printf '\nThe repository version should now be selected by PATH. Verify with:\n'
printf '  type -a dms\n'
printf '  dms version\n'
printf '\nStart it with:\n'
printf '  dms run\n'
